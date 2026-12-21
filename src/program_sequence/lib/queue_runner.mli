(** A queue run's loop (docs/design/Queue-Runner.md, Running): the next action
    from the progress, its run, the outcome recorded and saved, until every
    entry is passed or spent, a hard failure, or a stop. Pure but for the
    [game_steps] it is given. *)

type game_steps = {
  run_step : Queue_state.action -> Queue_format.step -> Queue_state.outcome;
      (** Runs one checkpoint of the action and says how it ended. *)
  save_progress : Queue_state.t -> unit;  (** Writes the progress file. *)
  stop_requested : unit -> bool;  (** A person asked the queue to stop. *)
}
(** What the loop does outside itself. *)

(** How the loop ended. *)
type ending =
  | All_done  (** Every entry passed or spent. *)
  | Hard_stop of string  (** A run failed other than by a miss. *)
  | Stopped  (** A person asked it to stop. *)

val run :
  game_steps -> Queue_format.t -> Queue_state.t -> Queue_state.t * ending
(** Runs from [state] (cleared of its last stop) and returns the last progress,
    saved. *)

val exit_code : ending -> int
(** 0, 1 for a hard stop, 130 for a stop. *)
