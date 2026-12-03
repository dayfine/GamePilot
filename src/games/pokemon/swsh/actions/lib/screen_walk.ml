module Leg = Stick_walk.Timed_legs
module Last_leg = Stick_walk.Last_leg
module Failure = Engine_run.Failure
module MF_reader = Motion_flow.Reader
module Stall = Motion_flow.Stall_detector
module Wall_slide = Motion_flow.Wall_slide_detector

type observation =
  | Overworld
  | Endpoint of Engine_rules.Stick_endpoint.t
  | Battle
  | Unknown

type screen = { at_ms : float; observation : observation }
type motion_frame = { at_ms : float; flow : Wire.Motion_flow.t option }
type race_outcome = Finished | Stopped of motion_frame

type motion_config = {
  stall : Stall.config;
  wall_slide : Wall_slide.config option;
}

let default_r_min = 0.25
let default_v_min = 0.02
let default_startup_grace_ms = 150.0
let default_stall_window_ms = 300.0
let default_max_angle_error_deg = 45.0
let default_slide_window_ms = 400.0

let default_motion : motion_config =
  {
    stall =
      {
        r_min = default_r_min;
        v_min = default_v_min;
        startup_grace_ms = default_startup_grace_ms;
        stall_window_ms = default_stall_window_ms;
      };
    wall_slide =
      Some
        {
          r_min = default_r_min;
          v_min = default_v_min;
          max_angle_error_deg = default_max_angle_error_deg;
          startup_grace_ms = default_startup_grace_ms;
          slide_window_ms = default_slide_window_ms;
        };
  }

type game_steps = {
  submit : Wire.command -> unit;
  race : Wire.command -> stop:(motion_frame -> bool) -> race_outcome;
  confirm_control : unit -> (unit, Failure.cause) result;
  read_screen : unit -> screen;
  log : string -> unit;
}

let ( let* ) = Result.bind
let battle = Failure.cause "battle_on_screen" "battle interrupted the walk"

let unknown =
  Failure.cause "walk_unknown_screen" "unrecognised screen during walk"

let early_end =
  Failure.cause "walk_early_end" "screen event before the last leg"

type stall_info = {
  sample : MF_reader.sample;
  stalled_ms : float;
  elapsed_ms : float;
}

type leg_monitor = {
  leg_index : int;
  heading_deg : float;
  r_min : float;
  mutable first_t_ms : float option;
  mutable stall : Stall.t;
  mutable wall_slide : (float * Wall_slide.t) option;
  mutable slide_logged : bool;
  mutable pending_logs : string list;
  mutable stalled : stall_info option;
}

let make_monitor ~(motion : motion_config) ~style ~leg_index ~heading_deg =
  let wall_slide =
    match (style, motion.wall_slide) with
    | Swsh_rules.Steer, Some (cfg : Wall_slide.config) ->
        Some (cfg.r_min, Wall_slide.create cfg ~expected_heading_deg:heading_deg)
    | Swsh_rules.Free_camera, _ | Swsh_rules.Steer, None -> None
  in
  {
    leg_index;
    heading_deg;
    r_min = motion.stall.r_min;
    first_t_ms = None;
    stall = Stall.create motion.stall;
    wall_slide;
    slide_logged = false;
    pending_logs = [];
    stalled = None;
  }

let reading_of_frame ~r_min frame =
  match frame.flow with
  | None -> MF_reader.Invalid Missing_probe
  | Some mf -> MF_reader.of_flow ~r_min mf

let format_heading = Option.fold ~none:"none" ~some:(Printf.sprintf "%.1f deg")

let format_wall_slide monitor ~(sample : MF_reader.sample) ~angle_error_deg
    ~sliding_ms =
  Printf.sprintf
    "SwSh walk wall-slide: leg %d (cmd %.1f deg, observed %s, err %.1f deg, \
     sliding %.0f ms, speed %.3f/s, resp %.2f)"
    monitor.leg_index monitor.heading_deg
    (format_heading sample.heading_deg)
    angle_error_deg sliding_ms sample.speed_per_s sample.response

let handle_slide_status monitor = function
  | Wall_slide.Sliding { sample; angle_error_deg; sliding_ms }
    when not monitor.slide_logged ->
      monitor.slide_logged <- true;
      let msg =
        format_wall_slide monitor ~sample ~angle_error_deg ~sliding_ms
      in
      monitor.pending_logs <- msg :: monitor.pending_logs
  | Wall_slide.Aligned _ -> monitor.slide_logged <- false
  | Wall_slide.Grace | Wall_slide.Drifting _ | Wall_slide.Paused _
  | Wall_slide.Sliding _ ->
      ()

let step_wall_slide monitor frame =
  match monitor.wall_slide with
  | None -> ()
  | Some (ws_r_min, ws) ->
      let reading = reading_of_frame ~r_min:ws_r_min frame in
      let ws', status = Wall_slide.step ws ~t_ms:frame.at_ms reading in
      monitor.wall_slide <- Some (ws_r_min, ws');
      handle_slide_status monitor status

let step_frame monitor frame =
  let first = Option.value monitor.first_t_ms ~default:frame.at_ms in
  if Option.is_none monitor.first_t_ms then monitor.first_t_ms <- Some first;
  let elapsed_ms = Float.max 0.0 (frame.at_ms -. first) in
  step_wall_slide monitor frame;
  let reading = reading_of_frame ~r_min:monitor.r_min frame in
  let stall', status = Stall.step monitor.stall ~t_ms:frame.at_ms reading in
  monitor.stall <- stall';
  match status with
  | Stall.Stalled { sample; stalled_ms } ->
      monitor.stalled <- Some { sample; stalled_ms; elapsed_ms };
      true
  | Stall.Grace | Stall.Moving _ | Stall.Slow _ | Stall.Paused _ -> false

let flush_logs steps monitor =
  let lines = List.rev monitor.pending_logs in
  monitor.pending_logs <- [];
  List.iter steps.log lines

let format_stall_detail ~label monitor frame =
  match monitor.stalled with
  | Some info ->
      let s = info.sample in
      Printf.sprintf
        "SwSh walk %s: leg %d (heading %.1f deg, elapsed %.0f ms, stalled %.0f \
         ms, speed %.3f/s, resp %.2f, coh %.2f, dt %.1f ms)"
        label monitor.leg_index monitor.heading_deg info.elapsed_ms
        info.stalled_ms s.speed_per_s s.response s.coherence s.dt_ms
  | None ->
      Printf.sprintf "SwSh walk %s: leg %d (heading %.1f deg) at %.0f ms" label
        monitor.leg_index monitor.heading_deg frame.at_ms

let stall_error steps monitor frame =
  let detail = format_stall_detail ~label:"stalled" monitor frame in
  steps.log detail;
  Error (Failure.cause "walk_stalled" detail)

let race_hold ~stop_on_stall steps monitor ~degrees duration_ms =
  match Switch.Stick_tilt.tilt ~degrees ~duration_ms ~release_ms:0 () with
  | Error reason -> Error (Failure.cause ~repeats:true "walk_stick" reason)
  | Ok cmd -> (
      let outcome = steps.race cmd ~stop:(step_frame monitor) in
      flush_logs steps monitor;
      match outcome with
      | Finished -> Ok ()
      | Stopped frame when stop_on_stall ->
          steps.log (format_stall_detail ~label:"wall-arrival" monitor frame);
          Ok ()
      | Stopped frame -> stall_error steps monitor frame)

let hold_before_last ~stop_on_stall steps ~motion ~style leg_index ~degrees
    duration_ms =
  let monitor = make_monitor ~motion ~style ~leg_index ~heading_deg:degrees in
  let* () = race_hold ~stop_on_stall steps monitor ~degrees duration_ms in
  match (steps.read_screen ()).observation with
  | Battle -> Error battle
  | Unknown -> Error unknown
  | Endpoint _ -> Error early_end
  | Overworld -> Ok ()

let wrong_endpoint endpoint =
  Failure.cause "walk_wrong_end"
    ("unexpected walk endpoint: " ^ Engine_rules.Stick_endpoint.name endpoint)

let check expected earliest_end_ms screen ~held_ms =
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

let run_last steps ~motion ~style ~leg_index endpoint earliest_end_ms
    (leg : Engine_rules.Stick_leg.t) =
  let monitor =
    make_monitor ~motion ~style ~leg_index ~heading_deg:leg.angle_deg
  in
  let game_steps =
    Last_leg.
      {
        hold_direction =
          race_hold ~stop_on_stall:false steps monitor ~degrees:leg.angle_deg;
        read_screen = steps.read_screen;
        read_at_ms = (fun screen -> screen.at_ms);
      }
  in
  match
    Last_leg.play game_steps ~budget:Command_time ~duration_ms:leg.walk_ms
      ~check:(check endpoint earliest_end_ms)
  with
  | Error cause -> Error cause
  | Ok (Ended outcome) -> outcome
  | Ok (Spent _) -> Error (timed_out endpoint leg.walk_ms)

let preceding_steps ~stop_on_stall steps ~motion ~style current_leg =
  let before_leg index _ = current_leg := index in
  let hold_direction ~degrees duration_ms =
    hold_before_last ~stop_on_stall steps ~motion ~style !current_leg ~degrees
      duration_ms
  in
  Leg.{ before_leg; hold_direction }

let walk_legs ~stop_on_stall steps ~motion (walk : Swsh_rules.walk) last
    preceding =
  if walk.wait_before_ms > 0 then
    steps.submit (Wire.Wait { wait_ms = walk.wait_before_ms });
  let* () = steps.confirm_control () in
  let game_steps =
    preceding_steps ~stop_on_stall steps ~motion ~style:walk.style (ref 0)
  in
  match walk.endpoint with
  | None -> Leg.play game_steps walk.legs
  | Some endpoint ->
      let* () = Leg.play game_steps (List.rev preceding) in
      run_last steps ~motion ~style:walk.style
        ~leg_index:(List.length preceding) endpoint walk.earliest_end_ms last

let run ?(motion = default_motion) ?(stop_on_stall = false) steps
    (walk : Swsh_rules.walk) =
  match List.rev walk.legs with
  | [] -> Error (Failure.cause ~repeats:true "walk_no_legs" "walk needs a leg")
  | last :: preceding ->
      walk_legs ~stop_on_stall steps ~motion walk last preceding

let run_waypoint_leg steps ~motion ~style leg_index
    (leg : Pokemon_waypoint.Route_compiler.leg) =
  let stick : Engine_rules.Stick_leg.t =
    { angle_deg = leg.heading_deg; walk_ms = leg.duration_ms }
  in
  match leg.stop with
  | (Time | Wall) as stop ->
      hold_before_last ~stop_on_stall:(stop = Wall) steps ~motion ~style
        leg_index ~degrees:leg.heading_deg leg.duration_ms
  | Dialog | Trainer_pan ->
      run_last steps ~motion ~style ~leg_index Dialog 0 stick
  | Door -> run_last steps ~motion ~style ~leg_index Fade_black 0 stick

let rec run_waypoint_seq steps ~motion ~style leg_index = function
  | [] -> Ok ()
  | leg :: rest ->
      let* () = run_waypoint_leg steps ~motion ~style leg_index leg in
      run_waypoint_seq steps ~motion ~style (leg_index + 1) rest

let run_waypoint_legs ?(motion = default_motion) ?(style = Swsh_rules.Steer)
    ?(wait_before_ms = 0) steps legs =
  match legs with
  | [] -> Ok ()
  | _ ->
      if wait_before_ms > 0 then
        steps.submit (Wire.Wait { wait_ms = wait_before_ms });
      let* () = steps.confirm_control () in
      run_waypoint_seq steps ~motion ~style 0 legs
