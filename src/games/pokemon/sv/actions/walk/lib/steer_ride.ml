module Leg = Stick_walk.Map_leg

type game_steps = {
  queue : Wire.command list -> unit;
  wait_until : float -> unit;
  submit : Wire.command list -> unit;
  read_position :
    last:Leg.point option -> (Leg.point option, Engine_run.Failure.cause) result;
  read_north : unit -> float option;
  overworld : unit -> bool;
  now : unit -> float;
  log : string -> unit;
}

type rider = { steps : game_steps; dash_from_px : float option }

type course = {
  start : int;
  length_px : float;
  steer_at : passed:int -> Leg.point -> (int * Leg.point) option;
}

type ending =
  | Arrived of Leg.point
  | Interrupted of { at : Leg.point; passed : int }
  | Lost of { from : Leg.point; heading : float; ridden_ms : int; passed : int }

let chunk_ms = 300
let max_doubts = 3

(* The ride stops when it has not steered on a read for [blind_chunks]
   chunks: reads it trusts but that do not agree can slide along a narrow
   ridge's minimap (12.02's neck) and would let it ride on unsteered. *)
let blind_chunks = 4
let max_blind_ms = blind_chunks * chunk_ms

(* [lead_ms]: the stick alone before the dash's click, as
   Story_input.dash_forward leads. [release_ms]: centred after the ride. *)
type timing = { lead_ms : int; release_ms : int }

let timing = { lead_ms = 400; release_ms = 400 }

(* A read within [slack_px] plus [share] of the ridden distance of the spot
   reckoned from the last trusted read is trusted: the minimap's icons can
   pull reads 50 to 100 px off. A trusted read within [agree_px] of that spot
   agrees with the read before it; only agreeing reads steer. *)
type trust = { slack_px : float; share : float; agree_px : float }

let trust = { slack_px = 12.; share = 0.5; agree_px = 6. }

(* The right stick turns the camera [rate] degrees per ms of full tilt
   (0.080 to 0.086 measured, riding and dashing). A chunk aims
   to turn [aim] of the heading's error, none within [deadband_deg]. *)
type steering = { rate : float; aim : float; deadband_deg : float }

let steering = { rate = 0.083; aim = 0.5; deadband_deg = 2. }

(* An N read shows the camera one chunk late, and can be degrees off: the
   heading moves [weight] of the way from the predicted one toward the read,
   compared with the heading predicted a chunk earlier. *)
type north = { weight : float }

let north = { weight = 0.5 }

(* The ride stops after [factor] times the ideal ride's ms plus [slack_ms]. *)
type budget = { factor : float; slack_ms : float }

let budget = { factor = 2.; slack_ms = 5000. }

type state = {
  trusted : Leg.point;
  trusted_ms : float;
  agreed : bool;  (** the last read was trusted and agreed *)
  steered_at : Leg.point;
      (** the last read that agreed after one that agreed: steered on *)
  steered_ms : float;
  heading : float;
  turning : float;  (** the right stick of the chunk that ran since the read *)
  queued : float;  (** the right stick of the chunk queued after it *)
  doubts : int;
  queued_end : float;
  passed : int;  (** the course's points behind *)
}

let ( let* ) = Result.bind
let half_turn_deg = 180.
let degrees_per_radian = half_turn_deg /. Float.pi

(* [d] degrees as -180..180, by {!Camera_turn.gap}. *)
let relative_deg d =
  Camera_turn.gap ~current:0. ~target:(d /. degrees_per_radian)
  *. degrees_per_radian

let clamp_tilt x = Float.max (-1.) (Float.min 1. x)

let bad_stick e =
  Engine_run.Failure.cause "bad_stick" ("SV steered ride: the stick: " ^ e)

let chunk_press ~dash ~hold_ms left_stick right_stick =
  let buttons = if dash then [ Wire.LStick ] else [] in
  Wire.press ~left_stick ~right_stick ~hold_ms ~cooldown_ms:0 buttons

(* The left stick forward, the right at [right_x], held [hold_ms]. *)
let chunk steps ~dash ~right_x ~hold_ms =
  let stick x y = Result.map_error bad_stick (Wire.stick x y) in
  let* l = stick 0. 1. in
  let* r = stick right_x 0. in
  Ok (steps.queue [ chunk_press ~dash ~hold_ms l r ])

let release steps = Sv_actions.Story_input.wait steps.submit timing.release_ms

let read_heading steps =
  Option.map Camera_turn.heading_of_north_angle (steps.read_north ())

let turn_deg tilt = tilt *. steering.rate *. float_of_int chunk_ms

(* The camera's heading: the one the chunk that ran since the last read
   turned it to, moved toward the N's read, which shows the last read's. *)
let heading_now st read =
  let p = st.heading +. turn_deg st.turning in
  match read with
  | Some h -> p +. (north.weight *. relative_deg (h -. st.heading))
  | None -> p

let steer_x ~heading ~target =
  let e = relative_deg (target -. heading) in
  if Float.abs e < steering.deadband_deg then 0.
  else clamp_tilt (steering.aim *. e /. turn_deg 1.)

(* The camera's heading once the chunk queued now has run, and the right
   stick toward [target] after it. *)
let steer st ~target =
  steer_x ~heading:(st.heading +. turn_deg st.queued) ~target

(* The spot the last trusted read and the ms since put the player. *)
let reckoned ~physics st ~now =
  Dead_reckoning.reckon physics st.trusted ~heading:st.heading
    ~hold_ms:(int_of_float (now -. st.trusted_ms))

(* The read, when it lies within reach of the reckoned spot, and whether it
   agrees with it. *)
let trusted_read steps ~physics st ~now =
  let spot = reckoned ~physics st ~now in
  let ridden_ms = int_of_float (now -. st.trusted_ms) in
  let reach =
    trust.slack_px
    +. (trust.share *. Dead_reckoning.hold_px physics ~hold_ms:ridden_ms)
  in
  Result.map
    (function
      | Some p when Walk_reads.distance p spot <= reach ->
          Some (p, Walk_reads.distance p spot <= trust.agree_px)
      | _ -> None)
    (steps.read_position ~last:(Some spot))

(* A lost ride hands on the last read it steered on, not the last trusted
   one: a trusted read that did not agree may have slid off the player. *)
let lost steps st ~now ~why =
  release steps;
  steps.log ("SV steered ride: " ^ why ^ "; stopping to read.");
  Lost
    {
      from = st.steered_at;
      heading = st.heading;
      ridden_ms = int_of_float (now -. st.steered_ms);
      passed = st.passed;
    }

type ride = {
  steps : game_steps;
  physics : Stick_walk.Move_physics.t;
  dash : bool;
  course : course;
  deadline : float;
}

(* Steering on two agreeing reads in a row; a lone read only moves the spot
   the next is checked against. *)
let steers st ~agrees = st.agreed && agrees

let steered st p ~agrees ~toward =
  if steers st ~agrees then steer st ~target:(Leg.bearing p toward) else 0.

let read_state st p ~agrees ~now ~passed =
  let steered_at, steered_ms =
    if steers st ~agrees then (p, now) else (st.steered_at, st.steered_ms)
  in
  {
    st with
    trusted = p;
    trusted_ms = now;
    agreed = agrees;
    doubts = 0;
    passed;
    steered_at;
    steered_ms;
  }

let blind st ~now = now -. st.steered_ms > float_of_int max_blind_ms

let rec tick ride st =
  let steps = ride.steps in
  steps.wait_until (st.queued_end -. float_of_int chunk_ms);
  let now = steps.now () in
  if not (steps.overworld ()) then (
    release steps;
    Ok (Interrupted { at = st.trusted; passed = st.passed }))
  else if now > ride.deadline then Ok (lost steps st ~now ~why:"out of time")
  else
    let n = read_heading steps in
    let heading = heading_now st n in
    let* read = trusted_read steps ~physics:ride.physics st ~now in
    let st = { st with heading } in
    match read with
    | Some (p, agrees) when steers st ~agrees -> on_read ride st p ~agrees ~now
    | _ when blind st ~now -> Ok (lost steps st ~now ~why:"no read to steer on")
    | Some (p, agrees) -> on_read ride st p ~agrees ~now
    | None when st.doubts + 1 >= max_doubts ->
        Ok (lost steps st ~now ~why:"no trusted read")
    | None -> next ride { st with agreed = false; doubts = st.doubts + 1 } 0.

and on_read ride st p ~agrees ~now =
  match ride.course.steer_at ~passed:st.passed p with
  | None ->
      release ride.steps;
      Ok (Arrived p)
  | Some (passed, toward) ->
      let right_x = steered st p ~agrees ~toward in
      next ride (read_state st p ~agrees ~now ~passed) right_x

and next ride st right_x =
  let* () = chunk ride.steps ~dash:ride.dash ~right_x ~hold_ms:chunk_ms in
  tick ride
    {
      st with
      turning = st.queued;
      queued = right_x;
      queued_end = st.queued_end +. float_of_int chunk_ms;
    }

(* The stick alone for the dash's lead, then one chunk queued ahead. *)
let start steps ~dash =
  let first = if dash then timing.lead_ms else chunk_ms in
  let t = steps.now () in
  let* () = chunk steps ~dash:false ~right_x:0. ~hold_ms:first in
  let* () = chunk steps ~dash ~right_x:0. ~hold_ms:chunk_ms in
  Ok (t +. float_of_int (first + chunk_ms))

let ms_per_s = 1000.

let first_state steps ~from ~course ~t0 ~queued_end =
  let heading =
    match (steps.read_north (), course.steer_at ~passed:course.start from) with
    | Some n, _ -> Camera_turn.heading_of_north_angle n
    | None, Some (_, toward) -> Leg.bearing from toward
    | None, None -> 0.
  in
  {
    trusted = from;
    trusted_ms = t0;
    agreed = true;
    steered_at = from;
    steered_ms = t0;
    heading;
    turning = 0.;
    queued = 0.;
    doubts = 0;
    queued_end;
    passed = course.start;
  }

let ride steps ~physics ~dash ~from course =
  let ideal_ms = course.length_px /. physics.Stick_walk.Move_physics.speed in
  let t0 = steps.now () in
  steps.log
    (Printf.sprintf "SV steered ride from %s, %.0f px%s."
       (Walk_reads.point_text (Some from))
       course.length_px
       (if dash then ", dashing" else ""));
  let* queued_end = start steps ~dash in
  tick
    {
      steps;
      physics;
      dash;
      course;
      deadline =
        t0 +. (budget.factor *. ideal_ms *. ms_per_s) +. budget.slack_ms;
    }
    (first_state steps ~from ~course ~t0 ~queued_end)

(* A ride can't turn the camera this far while riding: it turns first. *)
let big_turn_deg = 60.

let needs_turn steps ~heading =
  match steps.read_north () with
  | Some n ->
      Float.abs (relative_deg (heading -. Camera_turn.heading_of_north_angle n))
      > big_turn_deg
  | None -> true
