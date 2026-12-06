module Leg = Stick_walk.Timed_legs
module Last_leg = Stick_walk.Last_leg
module Failure = Engine_run.Failure

type observation =
  | Overworld
  | Endpoint of Engine_rules.Stick_endpoint.t
  | Battle
  | Unknown

type screen = { at_ms : float; observation : observation }

type motion_frame = Walk_monitor.motion_frame = {
  at_ms : float;
  flow : Wire.Motion_flow.t option;
}

type race_outcome = Finished | Stopped of motion_frame

type motion_config = Walk_monitor.config = {
  stall : Motion_flow.Stall_detector.config;
  wall_slide : Motion_flow.Wall_slide_detector.config option;
}

let default_motion : motion_config = Walk_monitor.default_config

type game_steps = {
  submit : Wire.command -> unit;
  race :
    Wire.command ->
    stop:(motion_frame -> bool) ->
    until_screen:bool ->
    race_outcome;
  confirm_control : unit -> (unit, Failure.cause) result;
  read_screen : unit -> screen;
  log : string -> unit;
}

type progress =
  | Done
  | Interrupted of {
      remaining : Swsh_rules.walk;
      stalled : bool;
      slide_heading_deg : float option;
      cause : Failure.cause;
    }

let ( let* ) = Result.bind
let battle = Failure.cause "battle_on_screen" "battle interrupted the walk"

let unknown =
  Failure.cause "walk_unknown_screen" "unrecognised screen during walk"

let early_end =
  Failure.cause "walk_early_end" "screen event before the last leg"

type walk_tracker = {
  stall_check : bool;
  mutable completed : int;
  mutable elapsed_ms : int;
  mutable slide_heading_deg : float option;
}

let make_tracker ~stall_check =
  { stall_check; completed = 0; elapsed_ms = 0; slide_heading_deg = None }

let make_monitor tracker ~motion ~style ~leg_index ~degrees =
  let detect_wall_slide = style = Swsh_rules.Steer in
  Walk_monitor.create ~config:motion ~stall_check:tracker.stall_check
    ~detect_wall_slide ~leg_index ~heading_deg:degrees

let sync_tracker tracker monitor =
  Option.iter
    (fun ms -> tracker.elapsed_ms <- ms)
    (Walk_monitor.progress_ms monitor);
  match Walk_monitor.slide_heading_deg monitor with
  | Some _ as heading -> tracker.slide_heading_deg <- heading
  | None -> ()

let stall_error steps monitor frame =
  let detail = Walk_monitor.format_stall ~label:"stalled" monitor frame in
  steps.log detail;
  Error (Failure.cause "walk_stalled" detail)

let finish_race ~stop_on_stall steps monitor = function
  | Finished -> Ok ()
  | Stopped frame when stop_on_stall ->
      steps.log (Walk_monitor.format_stall ~label:"wall-arrival" monitor frame);
      Ok ()
  | Stopped frame -> stall_error steps monitor frame

let race_hold ~stop_on_stall steps tracker monitor ~degrees duration_ms =
  let* cmd =
    Switch.Stick_tilt.tilt ~degrees ~duration_ms ~release_ms:0 ()
    |> Result.map_error (Failure.cause ~repeats:true "walk_stick")
  in
  let outcome =
    steps.race cmd ~stop:(Walk_monitor.step monitor) ~until_screen:false
  in
  Walk_monitor.flush_logs steps.log monitor;
  sync_tracker tracker monitor;
  finish_race ~stop_on_stall steps monitor outcome

let hold_before_last ~stop_on_stall steps ~tracker ~motion ~style leg_index
    ~degrees duration_ms =
  let monitor = make_monitor tracker ~motion ~style ~leg_index ~degrees in
  let* () =
    race_hold ~stop_on_stall steps tracker monitor ~degrees duration_ms
  in
  tracker.completed <- leg_index + 1;
  tracker.elapsed_ms <- 0;
  tracker.slide_heading_deg <- None;
  match (steps.read_screen ()).observation with
  | Battle -> Error battle
  | Unknown -> Error unknown
  | Endpoint _ -> Error early_end
  | Overworld -> Ok ()

let wrong_endpoint endpoint =
  Failure.cause "walk_wrong_end"
    ("unexpected walk endpoint: " ^ Engine_rules.Stick_endpoint.name endpoint)

let check tracker expected earliest_end_ms screen ~held_ms =
  tracker.elapsed_ms <- held_ms;
  match screen.observation with
  | Battle -> Some (Error battle)
  | Unknown -> Some (Error unknown)
  | Endpoint endpoint when endpoint <> expected ->
      Some (Error (wrong_endpoint endpoint))
  | Endpoint _ when held_ms >= earliest_end_ms -> Some (Ok ())
  | Overworld | Endpoint _ -> None

let timed_out endpoint duration_ms =
  Failure.cause "walk_no_end"
    (Printf.sprintf "%s did not show within %d ms of the last leg"
       (Engine_rules.Stick_endpoint.name endpoint)
       duration_ms)

let last_leg_steps steps tracker monitor degrees =
  let hold_direction =
    race_hold ~stop_on_stall:false steps tracker monitor ~degrees
  in
  Last_leg.
    {
      hold_direction;
      read_screen = steps.read_screen;
      read_at_ms = (fun screen -> screen.at_ms);
    }

(* A transition's first frames can read as another endpoint: the white fade
   into Motostoke rises from the bottom of the screen and first reads as a
   white dialog box (03.03, 2026-12-06). An unexpected endpoint is read again a
   few times before it counts. *)
let settle_polls = 5
let settle_poll_ms = 200

let settled_check steps tracker endpoint ~held_ms =
  let rec poll n =
    let verdict = check tracker endpoint 0 (steps.read_screen ()) ~held_ms in
    match verdict with
    | Some (Error { Failure.code = "walk_wrong_end"; _ }) when n > 0 ->
        steps.submit (Wire.Wait { wait_ms = settle_poll_ms });
        poll (n - 1)
    | _ -> verdict
  in
  poll settle_polls

(* The last leg is one hold that the race ends on the first frame off the
   overworld, so the stick never lets go before its endpoint. Holding it in
   250 ms slices with a screen read between them let the stick fall back to
   neutral each slice: the player stuttered across the Wild Area and covered
   less ground, so 03.02's walk to the fence note fell short on 2 of 5
   attempts (2026-12-06). *)
let run_held_last steps ~tracker monitor endpoint
    (leg : Engine_rules.Stick_leg.t) =
  let* cmd =
    Switch.Stick_tilt.tilt ~degrees:leg.angle_deg ~duration_ms:leg.walk_ms
      ~release_ms:0 ()
    |> Result.map_error (Failure.cause ~repeats:true "walk_stick")
  in
  let outcome =
    steps.race cmd ~stop:(Walk_monitor.step monitor) ~until_screen:true
  in
  Walk_monitor.flush_logs steps.log monitor;
  sync_tracker tracker monitor;
  let held_ms =
    match outcome with
    | Finished -> leg.walk_ms
    | Stopped _ -> tracker.elapsed_ms
  in
  match (settled_check steps tracker endpoint ~held_ms, outcome) with
  | Some result, _ -> result
  | None, Finished -> Error (timed_out endpoint leg.walk_ms)
  | None, Stopped frame -> stall_error steps monitor frame

let run_last steps ~tracker ~motion ~style ~leg_index endpoint earliest_end_ms
    (leg : Engine_rules.Stick_leg.t) =
  let monitor =
    make_monitor tracker ~motion ~style ~leg_index ~degrees:leg.angle_deg
  in
  if earliest_end_ms <= 0 then run_held_last steps ~tracker monitor endpoint leg
  else
    let game_steps = last_leg_steps steps tracker monitor leg.angle_deg in
    match
      Last_leg.play game_steps ~budget:Command_time ~duration_ms:leg.walk_ms
        ~check:(check tracker endpoint earliest_end_ms)
    with
    | Error cause -> Error cause
    | Ok (Ended outcome) -> outcome
    | Ok (Spent _) -> Error (timed_out endpoint leg.walk_ms)

let preceding_steps ~stop_on_stall steps ~tracker ~motion ~style current_leg =
  let before_leg index _ = current_leg := index in
  let hold_direction ~degrees duration_ms =
    hold_before_last ~stop_on_stall steps ~tracker ~motion ~style !current_leg
      ~degrees duration_ms
  in
  Leg.{ before_leg; hold_direction }

let walk_legs ~stop_on_stall steps ~tracker ~motion (walk : Swsh_rules.walk)
    last preceding =
  if walk.wait_before_ms > 0 then
    steps.submit (Wire.Wait { wait_ms = walk.wait_before_ms });
  let* () = steps.confirm_control () in
  let game_steps =
    preceding_steps ~stop_on_stall steps ~tracker ~motion ~style:walk.style
      (ref 0)
  in
  match walk.endpoint with
  | None -> Leg.play game_steps walk.legs
  | Some endpoint ->
      let* () = Leg.play game_steps (List.rev preceding) in
      run_last steps ~tracker ~motion ~style:walk.style
        ~leg_index:(List.length preceding) endpoint walk.earliest_end_ms last

let interrupted_walk walk tracker cause =
  Interrupted
    {
      remaining =
        Walk_remaining.walk walk ~completed:tracker.completed
          ~elapsed_ms:tracker.elapsed_ms;
      stalled = cause.Failure.code = "walk_stalled";
      slide_heading_deg = tracker.slide_heading_deg;
      cause;
    }

let no_legs_interrupted walk =
  let cause = Failure.cause ~repeats:true "walk_no_legs" "walk needs a leg" in
  Interrupted
    { remaining = walk; stalled = false; slide_heading_deg = None; cause }

let run_step ?(motion = default_motion) ?(stop_on_stall = false) steps
    (walk : Swsh_rules.walk) =
  match List.rev walk.legs with
  | [] -> no_legs_interrupted walk
  | last :: preceding ->
      let tracker = make_tracker ~stall_check:walk.stall_check in
      let outcome =
        walk_legs ~stop_on_stall steps ~tracker ~motion walk last preceding
      in
      Result.fold outcome
        ~ok:(fun () -> Done)
        ~error:(interrupted_walk walk tracker)

let run ?(motion = default_motion) ?(stop_on_stall = false) steps
    (walk : Swsh_rules.walk) =
  match run_step ~motion ~stop_on_stall steps walk with
  | Done -> Ok ()
  | Interrupted { cause; _ } -> Error cause

let run_waypoint_leg steps ~tracker ~motion ~style leg_index
    (leg : Pokemon_waypoint.Route_compiler.leg) =
  let stick : Engine_rules.Stick_leg.t =
    { angle_deg = leg.heading_deg; walk_ms = leg.duration_ms }
  in
  match leg.stop with
  | (Time | Wall) as stop ->
      hold_before_last ~stop_on_stall:(stop = Wall) steps ~tracker ~motion
        ~style leg_index ~degrees:leg.heading_deg leg.duration_ms
  | Dialog | Trainer_pan ->
      run_last steps ~tracker ~motion ~style ~leg_index Dialog 0 stick
  | Door -> run_last steps ~tracker ~motion ~style ~leg_index Fade_black 0 stick

let rec run_waypoint_seq steps ~tracker ~motion ~style leg_index = function
  | [] -> Ok ()
  | leg :: rest ->
      let* () = run_waypoint_leg steps ~tracker ~motion ~style leg_index leg in
      run_waypoint_seq steps ~tracker ~motion ~style (leg_index + 1) rest

let run_waypoint_legs ?(motion = default_motion) ?(style = Swsh_rules.Steer)
    ?(wait_before_ms = 0) steps legs =
  match legs with
  | [] -> Ok ()
  | _ ->
      if wait_before_ms > 0 then
        steps.submit (Wire.Wait { wait_ms = wait_before_ms });
      let* () = steps.confirm_control () in
      let tracker = make_tracker ~stall_check:true in
      run_waypoint_seq steps ~tracker ~motion ~style 0 legs
