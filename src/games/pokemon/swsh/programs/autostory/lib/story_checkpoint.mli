(** Run a SwSh AutoStory checkpoint with the checkpoint engine. *)

type game_steps = {
  walk : Swsh_actions.Screen_walk.game_steps;  (** Screen-relative movement. *)
  mash_until_overworld :
    flee:bool ->
    b_after_a:bool ->
    timeout_ms:int option ->
    (unit, Engine_run.Failure.cause) result;
      (** Clear dialog/cutscenes until free control, within [timeout_ms] (the
          step's own default when [None]). *)
  open_menu : unit -> (unit, Engine_run.Failure.cause) result;
      (** Open the X main menu. *)
  align_camera : Camera_aim.landmark -> (unit, Engine_run.Failure.cause) result;
      (** Aim the free camera at the plan's landmark. *)
  herd_wooloo : Swsh_rules.herd -> (unit, Engine_run.Failure.cause) result;
      (** Herd one pen of Turffield's Gym mission until its cutscene. *)
  load_map : string -> (Pokemon_waypoint.Waypoint_map.t, string) result;
      (** The SwSh waypoint map of that area, for [walk_route]. *)
  game_actions : (string * Swsh_engine.Game.game_action) list;
      (** Named game_action handlers (e.g. set_options); the run adds
          {!Gym_leader_battle}'s, built on [walk] and [mash_until_overworld]. *)
  read_position : unit -> Swsh_engine.Pose.observed option;
      (** The zone and spot identified by the game's readers. *)
  run_builtin :
    Swsh_engine.Plan.event -> (unit, Engine_run.Failure.cause) result;
      (** Execute a story action such as clearing a scene or saving. *)
  save : unit -> (unit, Engine_run.Failure.cause) result;
      (** Save the game at the end of a checkpoint when requested. *)
  log : string -> unit;  (** Log checkpoint progress. *)
}
(** Game observations and inputs supplied to AutoStory. *)

(** Why the checkpoint stopped. *)
type failure =
  | Preflight of string  (** The plan or starting pose failed validation. *)
  | Checkpoint of Swsh_engine.Failure.t  (** An event or end check failed. *)

val failure_to_string : failure -> string
(** Prints the reason, with the failed event ID when available. *)

val run :
  ?on_event:(int -> string Engine_run.Event_progress.t -> unit) ->
  ?save_end:bool ->
  game_steps ->
  Swsh_engine.Plan.t ->
  (unit, failure) result
(** Verify the start, run the events, and check the promised end pose. *)
