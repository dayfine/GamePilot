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
  area : string option;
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
  watch_area_banner : Area_watch.watch_banner;
  log : string -> unit;
}

type progress =
  | Done
  | Interrupted of {
      remaining : Swsh_rules.walk;
      stalled : bool;
      slide_heading_deg : float option;
      cause : Failure.cause;
      stopped_leg : int;
      ridden_ms : int;
    }

let ( let* ) = Result.bind

type walk_tracker = {
  stall_check : bool;
  arrives : motion_frame -> bool;
  mutable completed : int;
  mutable elapsed_ms : int;
  mutable ridden_ms : int;
  mutable slide_heading_deg : float option;
  mutable hit_wall : bool;
}

let make_tracker ?(arrives = fun _ -> false) ~stall_check () =
  {
    stall_check;
    arrives;
    completed = 0;
    elapsed_ms = 0;
    ridden_ms = 0;
    slide_heading_deg = None;
    hit_wall = false;
  }

let make_monitor tracker ~motion ~style ~leg_index ~degrees =
  let detect_wall_slide = style = Swsh_rules.Steer in
  Walk_monitor.create ~config:motion ~stall_check:tracker.stall_check
    ~detect_wall_slide ~leg_index ~heading_deg:degrees

let sync_tracker tracker monitor =
  Option.iter
    (fun ms -> tracker.elapsed_ms <- ms)
    (Walk_monitor.progress_ms monitor);
  Option.iter
    (fun ms -> tracker.ridden_ms <- ms)
    (Walk_monitor.ridden_ms monitor);
  match Walk_monitor.slide_heading_deg monitor with
  | Some _ as heading -> tracker.slide_heading_deg <- heading
  | None -> ()

let stall_error steps monitor frame =
  let detail = Walk_monitor.format_stall ~label:"stalled" monitor frame in
  steps.log detail;
  Error (Failure.cause "walk_stalled" detail)

let finish_race ~stop_on_stall steps tracker monitor = function
  | Finished -> Ok ()
  | Stopped frame when tracker.arrives frame ->
      steps.log "SwSh walk: area banner showed; stopping walk.";
      Error Area_watch.arrived
  | Stopped frame when stop_on_stall ->
      tracker.hit_wall <- true;
      steps.log (Walk_monitor.format_stall ~label:"wall-arrival" monitor frame);
      Ok ()
  | Stopped frame -> stall_error steps monitor frame

let race_hold ~stop_on_stall steps tracker monitor ~degrees duration_ms =
  let* cmd = Leg_press.press ~degrees duration_ms in
  let outcome =
    steps.race cmd ~stop:(Walk_monitor.step monitor) ~until_screen:false
  in
  Walk_monitor.flush_logs steps.log monitor;
  sync_tracker tracker monitor;
  finish_race ~stop_on_stall steps tracker monitor outcome

let hold_before_last ~stop_on_stall steps ~tracker ~motion ~style leg_index
    ~degrees duration_ms =
  let monitor = make_monitor tracker ~motion ~style ~leg_index ~degrees in
  let* () =
    race_hold ~stop_on_stall steps tracker monitor ~degrees duration_ms
  in
  tracker.completed <- leg_index + 1;
  tracker.elapsed_ms <- 0;
  tracker.ridden_ms <- 0;
  tracker.slide_heading_deg <- None;
  match (steps.read_screen ()).observation with
  | Battle -> Error Walk_failure.battle
  | Unknown -> Error Walk_failure.unknown
  | Endpoint _ -> Error Walk_failure.early_end
  | Overworld -> Ok ()

let check tracker expected earliest_end_ms screen ~held_ms =
  tracker.elapsed_ms <- held_ms;
  match screen.observation with
  | Battle -> Some (Error Walk_failure.battle)
  | Unknown -> Some (Error Walk_failure.unknown)
  | Endpoint endpoint when endpoint <> expected ->
      Some (Error (Walk_failure.wrong_endpoint endpoint))
  | Endpoint _ when held_ms >= earliest_end_ms -> Some (Ok ())
  | Overworld | Endpoint _ -> None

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

(* A transition's first frames can read as another endpoint: a white fade
   rising from the bottom of the screen first reads as a white dialog box. An
   unexpected endpoint is read again a few times before it counts. *)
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
   overworld, so the stick never lets go before its endpoint. Slicing it with
   screen reads in between lets the stick fall back to neutral, making the
   player stutter and cover less ground. *)
let run_held_last steps ~tracker monitor endpoint
    (leg : Engine_rules.Stick_leg.t) =
  let* cmd = Leg_press.press ~degrees:leg.angle_deg leg.walk_ms in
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
  | None, Finished -> Error (Walk_failure.timed_out endpoint leg.walk_ms)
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
    | Ok (Spent _) -> Error (Walk_failure.timed_out endpoint leg.walk_ms)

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
  | None ->
      let* () = Leg.play game_steps walk.legs in
      if walk.stop_on_wall && not tracker.hit_wall then
        Error Walk_failure.no_wall
      else Ok ()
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
      stopped_leg = tracker.completed;
      ridden_ms = tracker.ridden_ms;
    }

let run_step ?(motion = default_motion) ?(stop_on_stall = false) steps
    (walk : Swsh_rules.walk) =
  let arrives = Area_watch.arrives walk in
  let tracker = make_tracker ~arrives ~stall_check:walk.stall_check () in
  let walk_legs last preceding race =
    walk_legs ~stop_on_stall { steps with race } ~tracker ~motion walk last
      preceding
  in
  match List.rev walk.legs with
  | [] -> interrupted_walk walk tracker Walk_failure.no_legs
  | last :: preceding -> (
      match
        Area_watch.guard steps.race ~watch_banner:steps.watch_area_banner walk
          (walk_legs last preceding)
      with
      | Ok (), _ -> Done
      | Error cause, resumed -> interrupted_walk resumed tracker cause)

let run ?motion ?stop_on_stall steps walk =
  match run_step ?motion ?stop_on_stall steps walk with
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
      let tracker = make_tracker ~stall_check:true () in
      run_waypoint_seq steps ~tracker ~motion ~style 0 legs
