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

type interrupt = Continue | Talk_started | Battle_started | Fled

type game_steps = {
  read_position : unit -> (Leg.point option, Engine_run.Failure.cause) result;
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

let rec after_walk steps ~name physics (w : Leg.waypoint) leg =
  let* intr = steps.check_interrupt () in
  match intr with
  | Talk_started ->
      log steps ~name "reached the talk; the route left is skipped.";
      Ok (None, true)
  | Battle_started ->
      log steps ~name "a battle started; the route left is skipped.";
      Ok (None, true)
  | Fled ->
      log steps ~name
        (Printf.sprintf "resuming %s after fleeing wild battle." w.name);
      let fresh = Leg.start physics w.pin ~stop_radius:w.stop_radius in
      let* next_pos = steps.read_position () in
      follow_leg steps ~name physics w fresh next_pos
  | Continue ->
      let* next_pos = steps.read_position () in
      follow_leg steps ~name physics w leg next_pos

and follow_move steps ~name physics (w : Leg.waypoint) pos = function
  | _, Leg.Arrived ->
      log steps ~name
        (Printf.sprintf "arrived at %s %s." w.name (point_text pos));
      Ok (Some pos, false)
  | _, Off_target -> Error (off_target ~name w pos)
  | _, Pin_not_read -> Error (pin_lost ~name w)
  | leg, Read_again ->
      steps.wait_ms retry_wait_ms;
      let* next_pos = steps.read_position () in
      follow_leg steps ~name physics w leg next_pos
  | leg, Walk { heading; hold_ms; correction } ->
      let* () = move_step steps ~name w pos ~heading ~hold_ms ~correction in
      after_walk steps ~name physics w leg

and follow_leg steps ~name physics (w : Leg.waypoint) leg pos =
  let* intr = steps.check_interrupt () in
  match intr with
  | Talk_started ->
      log steps ~name "reached the talk; the route left is skipped.";
      Ok (Some pos, true)
  | Battle_started ->
      log steps ~name "a battle started; the route left is skipped.";
      Ok (Some pos, true)
  | Fled ->
      let fresh = Leg.start physics w.pin ~stop_radius:w.stop_radius in
      let* next_pos = steps.read_position () in
      follow_leg steps ~name physics w fresh next_pos
  | Continue -> follow_move steps ~name physics w pos (Leg.next leg pos)

let walk_waypoint steps ~name physics (pos, stopped) (w : Leg.waypoint) =
  if stopped then Ok (pos, true)
  else
    let leg = Leg.start physics w.pin ~stop_radius:w.stop_radius in
    let* pos =
      match pos with Some p -> Ok p | None -> steps.read_position ()
    in
    follow_leg steps ~name physics w leg pos

let fold_waypoints steps ~name physics waypoints =
  let step acc w =
    let* state = acc in
    walk_waypoint steps ~name physics state w
  in
  let* _ = List.fold_left step (Ok (None, false)) waypoints in
  Ok ()

let walk_route steps ~name ~by waypoints =
  match physics_of by with
  | Error e -> Error (Engine_run.Failure.cause ~repeats:true "bad_args" e)
  | Ok physics -> fold_waypoints steps ~name physics waypoints
