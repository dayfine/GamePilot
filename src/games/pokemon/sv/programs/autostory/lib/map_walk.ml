module Leg = Stick_walk.Map_leg
module Method = Stick_walk.Move_method

let ( let* ) = Result.bind

(* Measured on console A (Scarlet, 2026-12-01, 10 x 2000 ms legs on Poco Path):
   median 7.43 mm_px/s (mean 7.30, range 6.96..7.62); +/- 1 px reader precision. *)
let walk_physics : Stick_walk.Move_physics.t =
  { speed = 7.4; arrive_within = 4.0; corrections = 2 }

(* Measured on console A (Scarlet, 2026-12-02, 4 x 1500 ms ride legs west of
   Mesagoza West Gate on mesagoza_cortondo.pgm): median 13.3 mm_px/s (range
   12.65..13.50); +/- 1 px reader precision. *)
let ride_physics : Stick_walk.Move_physics.t =
  { speed = 13.3; arrive_within = 5.0; corrections = 2 }

let physics_of = function
  | Method.Walk -> Ok walk_physics
  | Method.Ride -> Ok ride_physics
  | Method.Run | Method.Ride_dash | Method.Glide | Method.Fly ->
      Error "SV has measured map physics for walk and ride alone."

type interrupt = Continue | Talk_started | Battle_started | Battle_over

type game_steps = {
  read_position :
    last:Leg.point option -> (Leg.point option, Engine_run.Failure.cause) result;
  check_interrupt : unit -> (interrupt, Engine_run.Failure.cause) result;
  face : heading_deg:float -> (unit, Engine_run.Failure.cause) result;
  walk_forward : hold_ms:int -> unit;
  wait_ms : int -> unit;
  log : string -> unit;
}

let retry_wait_ms = 250

let point_text = function
  | Some (p : Leg.point) -> Printf.sprintf "(%.1f, %.1f)" p.x p.y
  | None -> "none"

let log steps ~name line = steps.log ("SV " ^ name ^ ": " ^ line)

let off_target ~name (w : Leg.waypoint) pos =
  Engine_run.Failure.cause "leg_off_target"
    (Printf.sprintf "SV %s: wanted %s %s, at %s." name w.name
       (point_text (Some w.pin)) (point_text pos))

let pin_lost ~name (w : Leg.waypoint) =
  Engine_run.Failure.cause "map_pin_not_read"
    (Printf.sprintf "SV %s: minimap position not read on the way to %s." name
       w.name)

let move_step steps ~name (w : Leg.waypoint) pos ~heading ~hold_ms ~correction =
  let label =
    if correction = 0 then "walk" else Printf.sprintf "correction %d" correction
  in
  log steps ~name
    (Printf.sprintf "%s %s from %s -> %s, heading %.1f, hold %d ms." w.name
       label (point_text pos) (point_text (Some w.pin)) heading hold_ms);
  let* () = steps.face ~heading_deg:heading in
  steps.walk_forward ~hold_ms;
  Ok ()

(* A read farther from the last one than the move could have gone is a
   misread: 02.18's first console run (2026-12-06, Scarlet, night) read
   (1963, 718) right after a flee from (1202, 1274), and the 73 s correction
   it planned rode into the river. Read again, up to [implausible_reads]
   times, before taking no position. *)
let implausible_reads = 3
let slack_px = 25.0
let reach_factor = 1.5
let ms_per_s = 1000.0

let hold_px (physics : Stick_walk.Move_physics.t) ~hold_ms =
  physics.speed *. float_of_int hold_ms /. ms_per_s

let reach_px physics ~hold_ms =
  (hold_px physics ~hold_ms *. reach_factor) +. slack_px

let distance (a : Leg.point) (b : Leg.point) =
  Float.hypot (a.x -. b.x) (a.y -. b.y)

let implausible ~reach ~from pos =
  match (pos, from) with Some p, Some f -> distance p f > reach | _ -> false

let log_misread steps ~name ~from ~hold_ms ~reach (p : Leg.point option) =
  let d =
    match (p, from) with Some p, Some f -> distance p f | _ -> Float.nan
  in
  log steps ~name
    (Printf.sprintf
       "read %s is %.0f px from %s after a %d ms hold (at most %.0f): a \
        misread, reading again."
       (point_text p) d (point_text from) hold_ms reach)

let read_near steps ~name physics ~(from : Leg.point option) ~hold_ms =
  let reach = reach_px physics ~hold_ms in
  let rec go left =
    let* pos = steps.read_position ~last:from in
    if not (implausible ~reach ~from pos) then Ok pos
    else (
      log_misread steps ~name ~from ~hold_ms ~reach pos;
      if left = 0 then Ok None
      else (
        steps.wait_ms retry_wait_ms;
        go (left - 1)))
  in
  go implausible_reads

(* A read missed after a whole hold (no battle) takes the spot the hold should
   have reached: [speed] x [hold_ms] along [heading], at most
   [dead_reckon_limit] times in a row. 02.18's third console run (2026-12-06,
   Scarlet, night) lost the pin 40 px west of Cortondo West's Pokémon Center:
   the Center and fly icons on the ring and the town's icons on the stitched
   reference held the match under the reader's bar for two reads, though the
   minimap showed the spot the hold aimed at. *)
let dead_reckon_limit = 2
let half_turn_deg = 180.0
let degrees_to_radians = Float.pi /. half_turn_deg

let reckon (physics : Stick_walk.Move_physics.t) (from : Leg.point) ~heading
    ~hold_ms =
  let d = hold_px physics ~hold_ms in
  let h = heading *. degrees_to_radians in
  { Leg.x = from.x +. (d *. Float.sin h); y = from.y -. (d *. Float.cos h) }

let log_reckon steps ~name ~from ~heading ~hold_ms ~reckoned est =
  log steps ~name
    (Printf.sprintf
       "no read after the hold; going on from %s, %.0f deg x %d ms from %s \
        (estimate %d of %d)."
       (point_text (Some est)) heading hold_ms (point_text (Some from))
       (reckoned + 1) dead_reckon_limit)

let reckoned_pos steps ~name physics ~from ~heading ~hold_ms ~reckoned =
  match from with
  | Some f when reckoned < dead_reckon_limit ->
      let est = reckon physics f ~heading ~hold_ms in
      log_reckon steps ~name ~from:f ~heading ~hold_ms ~reckoned est;
      (Some est, reckoned + 1)
  | _ -> (None, reckoned)

let read_or_reckon steps ~name physics ~from ~heading ~hold_ms ~reckoned =
  let* pos = read_near steps ~name physics ~from ~hold_ms in
  match pos with
  | Some _ -> Ok (pos, 0)
  | None ->
      Ok (reckoned_pos steps ~name physics ~from ~heading ~hold_ms ~reckoned)

(* An arrival on a dead-reckoned spot reads once more, so the read's hint
   (and the next walk's start, {!game_steps.read_position}) is the estimate. *)
let confirm_estimate steps ~pos ~reckoned =
  if reckoned = 0 then Ok ()
  else Result.map ignore (steps.read_position ~last:pos)

(* A battle leaves the player in place: with no plausible read after one, go
   on from before the hold (02.21, 2026-12-06: an unhinted read rode 50 px off). *)
let after_battle steps ~name ~from read =
  match (read, from) with
  | None, Some p ->
      log steps ~name
        (Printf.sprintf "no read after the battle; going on from %s."
           (point_text (Some p)));
      Some p
  | _ -> read

let rec after_walk steps ~name physics (w : Leg.waypoint) leg ~from ~heading
    ~hold_ms ~reckoned =
  let* intr = steps.check_interrupt () in
  match intr with
  | Talk_started ->
      log steps ~name "reached the talk; the route left is skipped.";
      Ok (None, true)
  | Battle_started ->
      log steps ~name "a battle started; the route left is skipped.";
      Ok (None, true)
  | Battle_over ->
      log steps ~name (Printf.sprintf "resuming %s after a wild battle." w.name);
      let fresh = Leg.start physics w.pin ~stop_radius:w.stop_radius in
      let* read = read_near steps ~name physics ~from ~hold_ms in
      let next_pos = after_battle steps ~name ~from read in
      follow_leg steps ~name physics w fresh next_pos ~reckoned:0
  | Continue ->
      let* next_pos, reckoned =
        read_or_reckon steps ~name physics ~from ~heading ~hold_ms ~reckoned
      in
      follow_leg steps ~name physics w leg next_pos ~reckoned

and follow_move steps ~name physics (w : Leg.waypoint) pos ~reckoned = function
  | _, Leg.Arrived ->
      log steps ~name
        (Printf.sprintf "arrived at %s %s." w.name (point_text pos));
      let* () = confirm_estimate steps ~pos ~reckoned in
      Ok (Some pos, false)
  | _, Off_target -> Error (off_target ~name w pos)
  | _, Pin_not_read -> Error (pin_lost ~name w)
  | leg, Read_again ->
      steps.wait_ms retry_wait_ms;
      let* next_pos = steps.read_position ~last:pos in
      follow_leg steps ~name physics w leg next_pos ~reckoned
  | leg, Walk { heading; hold_ms; correction } ->
      let* () = move_step steps ~name w pos ~heading ~hold_ms ~correction in
      after_walk steps ~name physics w leg ~from:pos ~heading ~hold_ms ~reckoned

and follow_leg steps ~name physics (w : Leg.waypoint) leg pos ~reckoned =
  let* intr = steps.check_interrupt () in
  match intr with
  | Talk_started ->
      log steps ~name "reached the talk; the route left is skipped.";
      Ok (Some pos, true)
  | Battle_started ->
      log steps ~name "a battle started; the route left is skipped.";
      Ok (Some pos, true)
  | Battle_over ->
      let fresh = Leg.start physics w.pin ~stop_radius:w.stop_radius in
      let* next_pos = steps.read_position ~last:pos in
      follow_leg steps ~name physics w fresh next_pos ~reckoned:0
  | Continue ->
      follow_move steps ~name physics w pos ~reckoned (Leg.next leg pos)

(* A first read over [far_start_px] from the first waypoint is a misread
   (plans start beside it): read again near it (02.21, 2026-12-06: (1937, 496)
   at Area One Central planned a 104 s hold). *)
let far_start_px = 200.0

let log_far_start steps ~name (w : Leg.waypoint) (p : Leg.point) =
  log steps ~name
    (Printf.sprintf
       "first read %s is %.0f px from %s: a misread, reading again near it."
       (point_text (Some p)) (distance p w.pin) w.name)

let rec start_read steps ~name (w : Leg.waypoint) ~left ~last =
  let* pos = steps.read_position ~last in
  match pos with
  | Some p when distance p w.pin > far_start_px ->
      log_far_start steps ~name w p;
      if left = 0 then Ok None
      else start_read steps ~name w ~left:(left - 1) ~last:(Some w.pin)
  | _ -> Ok pos

let walk_waypoint steps ~name physics (pos, stopped) (w : Leg.waypoint) =
  if stopped then Ok (pos, true)
  else
    let leg = Leg.start physics w.pin ~stop_radius:w.stop_radius in
    let* pos =
      match pos with
      | Some p -> Ok p
      | None -> start_read steps ~name w ~left:implausible_reads ~last:None
    in
    follow_leg steps ~name physics w leg pos ~reckoned:0

(* A plan's start (its save spot) wins over a first read more than
   [start_trust_px] from it (02.21, 2026-12-06: icons at Area One Central's
   Pokémon Center made the first read (539, 892), 67 px off). *)
let start_trust_px = 30.0

let log_start steps ~name (start : Leg.point) pos =
  log steps ~name
    (Printf.sprintf
       "first read %s is not by the plan's start %s; starting there."
       (point_text pos) (point_text (Some start)))

let start_at steps ~name (start : Leg.point) =
  let* pos = steps.read_position ~last:(Some start) in
  match pos with
  | Some p when distance p start <= start_trust_px -> Ok (Some p)
  | _ ->
      log_start steps ~name start pos;
      Ok (Some start)

let fold_waypoints steps ~name physics ~first waypoints =
  let step acc w =
    let* state = acc in
    walk_waypoint steps ~name physics state w
  in
  let* _ = List.fold_left step (Ok (first, false)) waypoints in
  Ok ()

let walk_route ?start steps ~name ~by waypoints =
  match physics_of by with
  | Error e -> Error (Engine_run.Failure.cause ~repeats:true "bad_args" e)
  | Ok physics ->
      let* first =
        match start with
        | None -> Ok None
        | Some s -> Result.map Option.some (start_at steps ~name s)
      in
      fold_waypoints steps ~name physics ~first waypoints

let of_travel : Sv_rules.Walk_args.travel -> Method.t = function
  | On_foot -> Walk
  | Ride -> Ride

let of_point ({ x; y } : Sv_rules.Walk_args.point) : Leg.point = { x; y }

let of_waypoint
    ({ name; pin = { x; y }; stop_radius } : Sv_rules.Walk_args.waypoint) :
    Leg.waypoint =
  { name; pin = { x; y }; stop_radius }
