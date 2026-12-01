(** Run a SwSh AutoStory checkpoint with the checkpoint engine. *)

type game_steps = {
  walk : Swsh_actions.Screen_walk.game_steps;  (** Screen-relative movement. *)
  read_position : unit -> Swsh_engine.Pose.observed option;
      (** The zone and spot identified by the game's readers. *)
  run_builtin :
    Swsh_engine.Plan.event -> (unit, Engine_run.Failure.cause) result;
      (** Execute a story action such as clearing a scene or saving. *)
  log : string -> unit;  (** Log checkpoint progress. *)
}
(** Game observations and inputs supplied to AutoStory. *)

(** Why the checkpoint stopped. *)
type failure =
  | Preflight of string  (** The plan or starting pose failed validation. *)
  | Checkpoint of Swsh_engine.Failure.t  (** An event or end check failed. *)

val failure_to_string : failure -> string
(** Prints the reason, with the failed event ID when available. *)

val run : game_steps -> Swsh_engine.Plan.t -> (unit, failure) result
(** Verify the start, run the events, and check the promised end pose. *)
