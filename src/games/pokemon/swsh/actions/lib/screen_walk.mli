(** Screen-relative timed movement for Sword and Shield, guarded by
    [core.motion_flow@1] stall and wall-slide detection. *)

(** The facts the walk uses to stop or continue. *)
type observation =
  | Overworld  (** The game still shows the overworld. *)
  | Endpoint of Engine_rules.Stick_endpoint.t  (** A recognised screen event. *)
  | Battle  (** A battle interrupted movement. *)
  | Unknown  (** The reader could not classify the screen. *)

type screen = {
  at_ms : float;  (** Timestamp of the frame, in milliseconds. *)
  observation : observation;  (** The classified screen. *)
}
(** One read during a walk. *)

type motion_frame = Walk_monitor.motion_frame = {
  at_ms : float;  (** Daemon timestamp of the frame, in milliseconds. *)
  flow : Wire.Motion_flow.t option;
      (** Raw [core.motion_flow@1] reading on this frame, if present. *)
  area : string option;
      (** The area the settled name banner names on this frame, if any. *)
}
(** One frame observed while holding a stick direction. *)

(** How a monitored stick hold ended. *)
type race_outcome =
  | Finished  (** The hold ran to its full duration. *)
  | Stopped of motion_frame
      (** The stop predicate returned [true] on this frame and cancelled the
          hold early. *)

type motion_config = Walk_monitor.config = {
  stall : Motion_flow.Stall_detector.config;
      (** Thresholds and debounce windows for stall detection. *)
  wall_slide : Motion_flow.Wall_slide_detector.config option;
      (** Optional wall-slide detector settings, active on [Steer]
          (fixed-camera) legs. *)
}
(** Motion-flow stall and wall-slide settings for a walk. *)

val default_motion : motion_config
(** Default SwSh motion-flow thresholds for timed overworld walks. *)

type game_steps = {
  submit : Wire.command -> unit;  (** Complete one non-monitored command. *)
  race :
    Wire.command ->
    stop:(motion_frame -> bool) ->
    until_screen:bool ->
    race_outcome;
      (** Run one stick-hold command while checking each incoming frame; cancel
          early when [stop] returns [true] or, when [until_screen], on the first
          frame that is not the overworld (a fade, a dialog, a battle). *)
  confirm_control : unit -> (unit, Engine_run.Failure.cause) result;
      (** Verify free control with the game's own cue before moving. *)
  read_screen : unit -> screen;  (** Classify the screen after a hold. *)
  watch_area_banner : Area_watch.watch_banner;
      (** Run a walk with the area banner read on every frame. *)
  log : string -> unit;  (** Record stall and wall-slide diagnostics. *)
}
(** What the walk reads and does in the game. *)

(** Outcome of a resumable walk step: either completed, or stopped with the
    unspent portion of the walk so a caller can clear an interrupt or sidestep
    an obstacle and resume. *)
type progress =
  | Done  (** Every leg completed and any requested endpoint appeared. *)
  | Interrupted of {
      remaining : Swsh_rules.walk;
      stalled : bool;
      slide_heading_deg : float option;
      cause : Engine_run.Failure.cause;
      stopped_leg : int;
      ridden_ms : int;
    }
      (** The walk stopped early: [remaining] holds the legs left by flow
          progress, [slide_heading_deg] any wall-slide heading seen, and
          [stopped_leg] and [ridden_ms] the leg that was running and how long
          its stick was held ({!Walk_monitor.ridden_ms}). *)

val run_step :
  ?motion:motion_config ->
  ?stop_on_stall:bool ->
  game_steps ->
  Swsh_rules.walk ->
  progress
(** Run [walk] once, returning {!Done} or {!Interrupted} with the remaining legs
    and elapsed-time deduction, after the [area] check ({!Area_watch.guard}). A
    walk with [stop_on_area] ends as its area's banner shows; one with
    [stop_on_wall] fails if its legs run out without a stall. *)

val run :
  ?motion:motion_config ->
  ?stop_on_stall:bool ->
  game_steps ->
  Swsh_rules.walk ->
  (unit, Engine_run.Failure.cause) result
(** Hold earlier legs as timed, failing on a motion-flow stall (or a wall-slide
    on [Steer] legs), then slice the last leg until its endpoint. A stall is
    arrival with [stop_on_stall] (default [false]) and never seen without the
    walk's [stall_check]. Battles and unknown screens stop the walk. *)

val run_waypoint_legs :
  ?motion:motion_config ->
  ?style:Swsh_rules.walk_style ->
  ?wait_before_ms:int ->
  game_steps ->
  Pokemon_waypoint.Route_compiler.leg list ->
  (unit, Engine_run.Failure.cause) result
(** Execute a sequence of compiled waypoint legs. A motion-flow stall is arrival
    on a [Wall] leg and a failure on any other; [Dialog], [Trainer_pan] and
    [Door] legs slice until their screen endpoint. *)
