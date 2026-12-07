module Leg = Stick_walk.Map_leg
module Method = Stick_walk.Move_method

let ( let* ) = Result.bind

(* Measured on console A (Scarlet, 2026-12-01, 10 x 2000 ms legs on Poco Path):
   median 7.43 mm_px/s (mean 7.30, range 6.96..7.62); +/- 1 px reader precision. *)
let walk_physics : Stick_walk.Move_physics.t =
  { speed = 7.4; arrive_within = 4.0; corrections = 2 }

(* Measured on console A (Scarlet, 2026-12-02, 4 x 1500 ms ride legs west of
   Mesagoza West Gate on mesagoza_cortondo.pgm): median 13.3 mm_px/s (range
   12.65..13.50); +/- 1 px. Four corrections: two ran out short on rocky
   trails. *)
let ride_physics : Stick_walk.Move_physics.t =
  { speed = 13.3; arrive_within = 5.0; corrections = 4 }

(* Not measured yet: a guess, about 1.5 times the ride's. Measure it as the
   ride was (legs of one hold, by dash, read before and after) and replace it;
   until then the corrections take up the error. *)
let dash_physics : Stick_walk.Move_physics.t =
  { speed = 20.0; arrive_within = 6.0; corrections = 4 }

let physics_of = function
  | Method.Walk -> Ok walk_physics
  | Method.Ride -> Ok ride_physics
  | Method.Ride_dash -> Ok dash_physics
  | Method.Run | Method.Glide | Method.Fly ->
      Error "SV has map physics for walk, ride and dash alone."

type interrupt = Continue | Talk_started | Battle_started | Battle_over

type game_steps = {
  read_position :
    last:Leg.point option -> (Leg.point option, Engine_run.Failure.cause) result;
  check_interrupt : unit -> (interrupt, Engine_run.Failure.cause) result;
  face : heading_deg:float -> (unit, Engine_run.Failure.cause) result;
  walk_forward : hold_ms:int -> unit;
  read_on_map :
    around:Leg.point * float -> (Leg.point, Engine_run.Failure.cause) result;
  wait_ms : int -> unit;
  log : string -> unit;
}

let point_text = Walk_reads.point_text
let log steps ~name line = steps.log ("SV " ^ name ^ ": " ^ line)

let off_target ~name (w : Leg.waypoint) pos =
  Engine_run.Failure.cause "leg_off_target"
    (Printf.sprintf "SV %s: wanted %s %s, at %s." name w.name
       (point_text (Some w.pin)) (point_text pos))

let pin_lost ~name (w : Leg.waypoint) =
  Engine_run.Failure.cause "map_pin_not_read"
    (Printf.sprintf "SV %s: minimap position not read on the way to %s." name
       w.name)

(* A wild battle that starts while the camera turns hides the minimap's N: a
   failed turn checks the screen and, after a battle, turns once more. *)
let face steps ~heading_deg =
  match steps.face ~heading_deg with
  | Ok () -> Ok ()
  | Error e -> (
      match steps.check_interrupt () with
      | Ok Battle_over -> steps.face ~heading_deg
      | Ok (Continue | Talk_started | Battle_started) | Error _ -> Error e)

let move_step steps ~name (w : Leg.waypoint) pos ~heading ~hold_ms ~correction =
  let label =
    if correction = 0 then "walk" else Printf.sprintf "correction %d" correction
  in
  log steps ~name
    (Printf.sprintf "%s %s from %s -> %s, heading %.1f, hold %d ms." w.name
       label (point_text pos) (point_text (Some w.pin)) heading hold_ms);
  let* () = face steps ~heading_deg:heading in
  steps.walk_forward ~hold_ms;
  Ok ()

(* A read farther from the last one than the move could have gone is a
   misread ({!Walk_reads.read_near}), not a reason for a long correction. *)
let slack_px = 25.0
let reach_factor = 1.5
let hold_px = Dead_reckoning.hold_px

let reach_px physics ~hold_ms =
  (hold_px physics ~hold_ms *. reach_factor) +. slack_px

let distance = Walk_reads.distance

let reads steps ~name : Walk_reads.game_steps =
  {
    read_position = steps.read_position;
    read_on_map = steps.read_on_map;
    wait_ms = steps.wait_ms;
    log = log steps ~name;
  }

let read_near steps ~name physics ~from ~hold_ms =
  Walk_reads.read_near (reads steps ~name)
    ~reach:(reach_px physics ~hold_ms)
    ~from ~hold_ms

let log_reckon steps ~name ~from ~heading ~hold_ms ~reckoned est =
  log steps ~name
    (Printf.sprintf
       "no trusted read after the hold; going on from %s, %.0f deg x %d ms \
        from %s (estimate %d of %d)."
       (point_text (Some est)) heading hold_ms (point_text (Some from))
       (reckoned + 1) Dead_reckoning.limit)

let reckoned_pos steps ~name physics ~from ~heading ~hold_ms ~reckoned =
  match from with
  | Some f when reckoned < Dead_reckoning.limit ->
      let est = Dead_reckoning.reckon physics f ~heading ~hold_ms in
      log_reckon steps ~name ~from:f ~heading ~hold_ms ~reckoned est;
      (Some est, reckoned + 1)
  | _ -> (None, reckoned)

(* A read off the hold's dead-reckoned end is read again, then checked on
   the map ({!Walk_reads.check_reckoned}). *)
let check_reckoned steps ~name physics ~heading ~hold_ms = function
  | Some p, Some f ->
      Walk_reads.check_reckoned (reads steps ~name)
        ~reach:(reach_px physics ~hold_ms)
        ~from:f
        ~reckoned:(Dead_reckoning.reckon physics f ~heading ~hold_ms)
        ~hold_px:(hold_px physics ~hold_ms) p
  | pos, _ -> Ok pos

let read_or_reckon steps ~name physics ~from ~heading ~hold_ms ~reckoned =
  let* pos = read_near steps ~name physics ~from ~hold_ms in
  let* pos = check_reckoned steps ~name physics ~heading ~hold_ms (pos, from) in
  match pos with
  | Some _ -> Ok (pos, 0)
  | None ->
      Ok (reckoned_pos steps ~name physics ~from ~heading ~hold_ms ~reckoned)

(* An arrival on a dead-reckoned spot reads once more, so the read's hint
   (and the next walk's start, {!game_steps.read_position}) is the estimate.
   The estimates in a row carry on to the next waypoint until a read. *)
let confirm_estimate steps ~pos ~reckoned =
  if reckoned = 0 then Ok 0
  else
    let* read = steps.read_position ~last:pos in
    Ok (if Option.is_some read then 0 else reckoned)

(* A battle leaves the player in place: with no plausible read after one, go
   on from before the hold rather than trust an unhinted read. *)
let after_battle steps ~name ~from read =
  match (read, from) with
  | None, Some p ->
      log steps ~name
        (Printf.sprintf "no read after the battle; going on from %s."
           (point_text (Some p)));
      Some p
  | _ -> read

let side_steps steps ~name : Sidestep.game_steps =
  {
    face = steps.face;
    walk_forward = steps.walk_forward;
    log = log steps ~name;
  }

let unstick steps ~name physics ~from ~heading ~hold_ms ~correction next_pos =
  match (from, next_pos) with
  | Some f, Some p
    when Sidestep.stuck ~moved_px:(distance f p)
           ~hold_px:(hold_px physics ~hold_ms) ->
      let* () = Sidestep.step (side_steps steps ~name) ~heading ~correction in
      read_near steps ~name physics ~from:next_pos ~hold_ms:Sidestep.hold_ms
  | _ -> Ok next_pos

(* Each battle or call restarts the leg; a waypoint that they interrupt again
   and again fails after [max_resumes] restarts instead of looping. The next
   waypoint counts afresh, so a long route that meets a few battles on each
   leg still walks. *)
let max_resumes = 4

let interrupted ~name (w : Leg.waypoint) ~resumes =
  Engine_run.Failure.cause "leg_interrupted"
    (Printf.sprintf
       "SV %s: %s interrupted %d times; something stops the walk there." name
       w.name resumes)

let resume ~name w ~resumes =
  if resumes >= max_resumes then Error (interrupted ~name w ~resumes)
  else Ok (resumes + 1)

let rec after_walk steps ~name physics (w : Leg.waypoint) leg ~from ~heading
    ~hold_ms ~correction ~reckoned ~resumes =
  let* intr = steps.check_interrupt () in
  match intr with
  | Talk_started ->
      log steps ~name "reached the talk; the route left is skipped.";
      Ok (None, true, reckoned)
  | Battle_started ->
      log steps ~name "a battle started; the route left is skipped.";
      Ok (None, true, reckoned)
  | Battle_over ->
      let* resumes = resume ~name w ~resumes in
      log steps ~name (Printf.sprintf "resuming %s after a wild battle." w.name);
      let fresh = Leg.start physics w.pin ~stop_radius:w.stop_radius in
      let* read = read_near steps ~name physics ~from ~hold_ms in
      let next_pos = after_battle steps ~name ~from read in
      follow_leg steps ~name physics w fresh next_pos ~reckoned:0 ~resumes
  | Continue ->
      let* next_pos, reckoned =
        read_or_reckon steps ~name physics ~from ~heading ~hold_ms ~reckoned
      in
      let* next_pos =
        unstick steps ~name physics ~from ~heading ~hold_ms ~correction next_pos
      in
      follow_leg steps ~name physics w leg next_pos ~reckoned ~resumes

and follow_move steps ~name physics (w : Leg.waypoint) pos ~reckoned ~resumes =
  function
  | _, Leg.Arrived ->
      log steps ~name
        (Printf.sprintf "arrived at %s %s." w.name (point_text pos));
      let* reckoned = confirm_estimate steps ~pos ~reckoned in
      Ok (Some pos, false, reckoned)
  | _, Off_target -> Error (off_target ~name w pos)
  | _, Pin_not_read -> Error (pin_lost ~name w)
  | leg, Read_again ->
      steps.wait_ms Walk_reads.retry_wait_ms;
      let* next_pos = steps.read_position ~last:pos in
      follow_leg steps ~name physics w leg next_pos ~reckoned ~resumes
  | leg, Walk { heading; hold_ms; correction } ->
      let* () = move_step steps ~name w pos ~heading ~hold_ms ~correction in
      after_walk steps ~name physics w leg ~from:pos ~heading ~hold_ms
        ~correction ~reckoned ~resumes

and follow_leg steps ~name physics (w : Leg.waypoint) leg pos ~reckoned ~resumes
    =
  let* intr = steps.check_interrupt () in
  match intr with
  | Talk_started ->
      log steps ~name "reached the talk; the route left is skipped.";
      Ok (Some pos, true, reckoned)
  | Battle_started ->
      log steps ~name "a battle started; the route left is skipped.";
      Ok (Some pos, true, reckoned)
  | Battle_over ->
      let* resumes = resume ~name w ~resumes in
      let fresh = Leg.start physics w.pin ~stop_radius:w.stop_radius in
      let* next_pos = steps.read_position ~last:pos in
      follow_leg steps ~name physics w fresh next_pos ~reckoned:0 ~resumes
  | Continue ->
      follow_move steps ~name physics w pos ~reckoned ~resumes
        (Leg.next leg pos)

let walk_waypoint steps ~name physics (pos, stopped, reckoned)
    (w : Leg.waypoint) =
  if stopped then Ok (pos, true, reckoned)
  else
    let leg = Leg.start physics w.pin ~stop_radius:w.stop_radius in
    let* pos =
      match pos with
      | Some p -> Ok p
      | None -> Walk_reads.start_read (reads steps ~name) w ~last:None
    in
    follow_leg steps ~name physics w leg pos ~reckoned ~resumes:0

let fold_waypoints steps ~name physics ~first waypoints =
  let step acc w =
    let* state = acc in
    walk_waypoint steps ~name physics state w
  in
  let* _ = List.fold_left step (Ok (first, false, 0)) waypoints in
  Ok ()

(* [Some p]: the walk starts from [p] (a plan start's read, or the start); [None]:
   the first waypoint's walk reads where it starts. *)
let first_position steps ~name = function
  | None -> Ok None
  | Some s -> Result.map Option.some (Walk_reads.start_at (reads steps ~name) s)

let walk_route ?start steps ~name ~by waypoints =
  match physics_of by with
  | Error e -> Error (Engine_run.Failure.cause ~repeats:true "bad_args" e)
  | Ok physics ->
      let* first = first_position steps ~name start in
      fold_waypoints steps ~name physics ~first waypoints

let of_travel : Sv_rules.Walk_args.travel -> Method.t = function
  | On_foot -> Walk
  | Ride -> Ride
  | Ride_dash -> Ride_dash

let of_point ({ x; y } : Sv_rules.Walk_args.point) : Leg.point = { x; y }

let of_waypoint
    ({ name; pin = { x; y }; stop_radius } : Sv_rules.Walk_args.waypoint) :
    Leg.waypoint =
  { name; pin = { x; y }; stop_radius }
