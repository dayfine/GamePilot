module MF_reader = Motion_flow.Reader
module Stall = Motion_flow.Stall_detector
module Wall_slide = Motion_flow.Wall_slide_detector

type motion_frame = {
  at_ms : float;
  flow : Wire.Motion_flow.t option;
  area : string option;
}

type config = { stall : Stall.config; wall_slide : Wall_slide.config option }

let default_r_min = 0.25
let default_v_min = 0.02
let default_startup_grace_ms = 150.0
let default_stall_window_ms = 300.0
let default_max_angle_error_deg = 45.0
let default_slide_window_ms = 400.0
let max_progress_angle_error_deg = 90.0

let default_config : config =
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

type stall_info = {
  sample : MF_reader.sample;
  stalled_ms : float;
  elapsed_ms : float;
}

type t = {
  stall_check : bool;
  leg_index : int;
  heading_deg : float;
  r_min : float;
  mutable first_t_ms : float option;
  mutable last_t_ms : float option;
  mutable last_elapsed_ms : int option;
  mutable moved_ms : float;
  mutable stall : Stall.t;
  mutable wall_slide : (float * Wall_slide.t) option;
  mutable slide_logged : bool;
  mutable slide_heading_deg : float option;
  mutable pending_logs : string list;
  mutable stalled : stall_info option;
}

let create ~(config : config) ~stall_check ~detect_wall_slide ~leg_index
    ~heading_deg =
  let wall_slide =
    match (detect_wall_slide, config.wall_slide) with
    | true, Some (cfg : Wall_slide.config) ->
        Some (cfg.r_min, Wall_slide.create cfg ~expected_heading_deg:heading_deg)
    | false, _ | true, None -> None
  in
  {
    stall_check;
    leg_index;
    heading_deg;
    r_min = config.stall.r_min;
    first_t_ms = None;
    last_t_ms = None;
    last_elapsed_ms = None;
    moved_ms = 0.0;
    stall = Stall.create config.stall;
    wall_slide;
    slide_logged = false;
    slide_heading_deg = None;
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
      monitor.slide_heading_deg <- sample.heading_deg;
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
  | None -> None
  | Some (ws_r_min, ws) ->
      let reading = reading_of_frame ~r_min:ws_r_min frame in
      let ws', status = Wall_slide.step ws ~t_ms:frame.at_ms reading in
      monitor.wall_slide <- Some (ws_r_min, ws');
      handle_slide_status monitor status;
      Some status

let is_forward_heading = function
  | Some (Wall_slide.Drifting { angle_error_deg; _ })
  | Some (Wall_slide.Sliding { angle_error_deg; _ }) ->
      angle_error_deg <= max_progress_angle_error_deg
  | None
  | Some Wall_slide.Grace
  | Some (Wall_slide.Aligned _)
  | Some (Wall_slide.Paused _) ->
      true

let is_forward_progress ~stall_status ~slide_status =
  match stall_status with
  | Stall.Grace | Stall.Moving _ -> is_forward_heading slide_status
  | Stall.Slow _ | Stall.Paused _ | Stall.Stalled _ -> false

let step monitor frame =
  let first = Option.value monitor.first_t_ms ~default:frame.at_ms in
  if Option.is_none monitor.first_t_ms then monitor.first_t_ms <- Some first;
  let dt_ms =
    match monitor.last_t_ms with
    | None -> 0.0
    | Some prev -> Float.max 0.0 (frame.at_ms -. prev)
  in
  monitor.last_t_ms <- Some frame.at_ms;
  let elapsed_ms = Float.max 0.0 (frame.at_ms -. first) in
  monitor.last_elapsed_ms <- Some (Float.to_int elapsed_ms);
  let slide_status = step_wall_slide monitor frame in
  let reading = reading_of_frame ~r_min:monitor.r_min frame in
  let stall', status = Stall.step monitor.stall ~t_ms:frame.at_ms reading in
  monitor.stall <- stall';
  if is_forward_progress ~stall_status:status ~slide_status then
    monitor.moved_ms <- monitor.moved_ms +. dt_ms;
  match status with
  | Stall.Stalled { sample; stalled_ms } ->
      monitor.stalled <- Some { sample; stalled_ms; elapsed_ms };
      monitor.stall_check
  | Stall.Grace | Stall.Moving _ | Stall.Slow _ | Stall.Paused _ -> false

let elapsed_ms monitor = monitor.last_elapsed_ms

let progress_ms monitor =
  if monitor.stall_check then
    Option.map (fun _ -> Float.to_int monitor.moved_ms) monitor.last_elapsed_ms
  else monitor.last_elapsed_ms

(* A battle's charge stops the bike a stall window before the stall is called:
   that window was not ridden. *)
let ridden_ms monitor =
  match (monitor.stall_check, monitor.stalled) with
  | true, Some info ->
      Option.map
        (fun _ -> Float.to_int (info.elapsed_ms -. info.stalled_ms))
        monitor.last_elapsed_ms
  | _ -> monitor.last_elapsed_ms

let slide_heading_deg monitor = monitor.slide_heading_deg

let flush_logs log monitor =
  let lines = List.rev monitor.pending_logs in
  monitor.pending_logs <- [];
  List.iter log lines

let format_stall ~label monitor frame =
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
