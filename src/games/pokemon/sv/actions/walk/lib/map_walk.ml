module Leg = Stick_walk.Map_leg
module Method = Stick_walk.Move_method

let ( let* ) = Result.bind

let walk_physics : Stick_walk.Move_physics.t =
  { speed = 7.4; arrive_within = 4.0; corrections = 2 }

(* Four corrections: two can run out short on rocky trails. *)
let ride_physics : Stick_walk.Move_physics.t =
  { speed = 13.3; arrive_within = 5.0; corrections = 4 }

(* A guess; the corrections take up its error. *)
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
  walk_forward : hold_ms:int -> int;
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

let estimate_hold_ms = Hold_cap.estimate_hold_ms

(* The ms held: the whole hold, or up to the battle that cut it. *)
let move_step steps ~name (w : Leg.waypoint) pos ~heading ~hold_ms ~correction
    ~confirm ~reckoned =
  let label =
    if correction = 0 then "walk" else Printf.sprintf "correction %d" correction
  in
  let planned_ms = hold_ms in
  let hold_ms = min hold_ms (Hold_cap.cap_ms ~confirm ~reckoned) in
  log steps ~name
    (Printf.sprintf "%s %s from %s -> %s, heading %.1f, %s." w.name label
       (point_text pos) (point_text (Some w.pin)) heading
       (Hold_cap.hold_text ~planned_ms hold_ms));
  let* () = face steps ~heading_deg:heading in
  Ok (steps.walk_forward ~hold_ms)

let hold_px = Dead_reckoning.hold_px
let distance = Walk_reads.distance

let reads steps ~name : Walk_reads.game_steps =
  {
    read_position = steps.read_position;
    read_on_map = steps.read_on_map;
    wait_ms = steps.wait_ms;
    log = log steps ~name;
  }

let read_near steps ~name = Dead_reckoning.read_near (reads steps ~name)

let side_steps steps ~name : Sidestep.game_steps =
  {
    face = steps.face;
    walk_forward = (fun ~hold_ms -> ignore (steps.walk_forward ~hold_ms : int));
    log = log steps ~name;
  }

let map_checks_per_hold =
  Dead_reckoning.read_or_reckon_map_checks + Walk_reads.read_near_map_checks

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
   waypoint counts afresh. Eight: an open-field leg can meet a strong wild one
   again and again; the event's time limit bounds the walk. *)
let max_resumes = 8

let interrupted ~name (w : Leg.waypoint) ~resumes =
  Engine_run.Failure.cause "leg_interrupted"
    (Printf.sprintf
       "SV %s: %s interrupted %d times; something stops the walk there." name
       w.name resumes)

let watch_stall ~name ~watch w ~hold_ms pos =
  match Option.map (Stall_watch.check watch ~name w ~hold_ms) pos with
  | Some (Error e) -> Error e
  | _ -> Ok pos

let resume ~name w ~resumes =
  if resumes >= max_resumes then Error (interrupted ~name w ~resumes)
  else Ok (resumes + 1)

(* What a leg walks along: its stall watch, its line ({!Leg_line}), and
   whether its waypoint is a confirm one ({!Confirm_arrival}). *)
type along = { watch : Stall_watch.t; line : Leg_line.t; confirm : bool }

(* The rejoin leg ({!Leg_line.rejoin_waypoint}): no line of its own. *)
let to_line (back : Leg.waypoint) =
  {
    watch = Stall_watch.create ();
    line = (back.pin, back.pin);
    confirm = false;
  }

let rec after_walk steps ~name ~along physics (w : Leg.waypoint) leg ~from
    ~heading ~hold_ms ~correction ~reckoned ~resumes =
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
      log steps ~name
        (Printf.sprintf "resuming %s after a wild battle %d ms into the hold."
           w.name hold_ms);
      let* next_pos, reckoned =
        Dead_reckoning.after_battle (reads steps ~name) physics ~from ~heading
          ~hold_ms ~reckoned
      in
      rejoin steps ~name ~along physics w next_pos ~reckoned ~resumes
  | Continue ->
      let* next_pos, reckoned =
        Dead_reckoning.read_or_reckon (reads steps ~name) physics ~from ~heading
          ~hold_ms ~reckoned
      in
      let* next_pos =
        unstick steps ~name physics ~from ~heading ~hold_ms ~correction next_pos
      in
      let* next_pos =
        watch_stall ~name ~watch:along.watch w ~hold_ms next_pos
      in
      follow_leg steps ~name ~along physics w leg next_pos ~reckoned ~resumes

(* A capped hold is a look ahead, not one of the leg's corrections: the leg
   goes on as [before] it, so a long leg from an estimate keeps its budget. *)
and follow_move steps ~name ~along physics (w : Leg.waypoint) pos ~reckoned
    ~resumes ~before = function
  | _, Leg.Arrived -> arrive steps ~name ~along physics w pos ~reckoned ~resumes
  | _, Off_target -> Error (off_target ~name w pos)
  | _, Pin_not_read -> Error (pin_lost ~name w)
  | leg, Read_again ->
      steps.wait_ms Walk_reads.retry_wait_ms;
      let* next_pos = steps.read_position ~last:pos in
      follow_leg steps ~name ~along physics w leg next_pos ~reckoned ~resumes
  | leg, Walk { heading; hold_ms; correction } ->
      let confirm = along.confirm in
      let leg =
        if Hold_cap.capped ~confirm ~reckoned hold_ms then before else leg
      in
      let* hold_ms =
        move_step steps ~name w pos ~heading ~hold_ms ~correction ~confirm
          ~reckoned
      in
      after_walk steps ~name ~along physics w leg ~from:pos ~heading ~hold_ms
        ~correction ~reckoned ~resumes

(* Walking on from two reads, the stall watch starts afresh: no estimate; a
   restart no closer to the pin than the last one steps aside first. *)
and arrive steps ~name ~along physics (w : Leg.waypoint) pos ~reckoned ~resumes
    =
  let* verdict =
    if along.confirm then
      Confirm_arrival.check (reads steps ~name) physics ~name w ~reckoned
    else Arrival_check.check (reads steps ~name) physics w pos ~reckoned
  in
  match verdict with
  | Confirmed p -> Ok (Some p, false, 0)
  | Elsewhere p ->
      let* resumes = resume ~name w ~resumes in
      let fresh = Leg.start physics w.pin ~stop_radius:w.stop_radius in
      let* () =
        Restart_step.step_aside (side_steps steps ~name) ~watch:along.watch
          ~from:p ~pin:w.pin ~correction:resumes
      in
      follow_leg steps ~name ~along physics w fresh (Some p) ~reckoned:0
        ~resumes
  | Unconfirmed -> Ok (Some pos, false, reckoned)

and follow_leg steps ~name ~along physics (w : Leg.waypoint) leg pos ~reckoned
    ~resumes =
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
      let* next_pos, reckoned =
        Dead_reckoning.after_battle (reads steps ~name) physics ~from:pos
          ~heading:0. ~hold_ms:0 ~reckoned
      in
      rejoin steps ~name ~along physics w next_pos ~reckoned ~resumes
  | Continue ->
      follow_move steps ~name ~along physics w pos ~reckoned ~resumes
        ~before:leg (Leg.next leg pos)

(* A leg restarted off its line goes by way of it ({!Leg_line.rejoin}). *)
and rejoin steps ~name ~along physics (w : Leg.waypoint) pos ~reckoned ~resumes
    =
  let fresh = Leg.start physics w.pin ~stop_radius:w.stop_radius in
  let on_to_waypoint = function
    | Ok (p, false, r) ->
        follow_leg steps ~name ~along physics w fresh (Option.join p)
          ~reckoned:r ~resumes
    | walked -> walked
  in
  match Option.bind pos (Leg_line.rejoin_waypoint along.line w) with
  | None -> on_to_waypoint (Ok (Some pos, false, reckoned))
  | Some (back : Leg.waypoint) ->
      log steps ~name (Leg_line.rejoin_text pos back);
      on_to_waypoint
        (follow_leg steps ~name ~along:(to_line back) physics back
           (Leg.start physics back.pin ~stop_radius:back.stop_radius)
           pos ~reckoned ~resumes)

let walk_waypoint steps ~name physics ~confirm ~prev (pos, stopped, reckoned)
    (w : Leg.waypoint) =
  if stopped then Ok (pos, true, reckoned)
  else
    let leg = Leg.start physics w.pin ~stop_radius:w.stop_radius in
    let* pos =
      match pos with
      | Some p -> Ok p
      | None -> Walk_reads.start_read (reads steps ~name) w ~last:None
    in
    let first = Option.value prev ~default:(Option.value pos ~default:w.pin) in
    let along =
      {
        watch = Stall_watch.create ();
        line = (first, w.pin);
        confirm = List.mem w.name confirm;
      }
    in
    follow_leg steps ~name ~along physics w leg pos ~reckoned ~resumes:0

let fold_waypoints steps ~name physics ~confirm ~first waypoints =
  let go acc (w : Leg.waypoint) =
    let* state, prev = acc in
    walk_waypoint steps ~name physics ~confirm ~prev state w
    |> Result.map (fun state -> (state, Some w.pin))
  in
  let* walked, _ = List.fold_left go (Ok ((first, false, 0), None)) waypoints in
  Arrival_check.at_walk_end ~name waypoints walked

(* [Some p]: the walk starts from [p] (a plan start's read, or the start); [None]:
   the first waypoint's walk reads where it starts. *)
let first_position steps ~name = function
  | None -> Ok None
  | Some s -> Result.map Option.some (Walk_reads.start_at (reads steps ~name) s)

let walk_route ?start ?(confirm = []) steps ~name ~by waypoints =
  match physics_of by with
  | Error e -> Error (Engine_run.Failure.cause ~repeats:true "bad_args" e)
  | Ok physics ->
      let* first = first_position steps ~name start in
      fold_waypoints steps ~name physics ~confirm ~first waypoints
