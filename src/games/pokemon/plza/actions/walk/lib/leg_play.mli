(** A walk's timed legs played on the left stick, as
    [PokemonLZA_AutoStoryWalks.cpp] plays them: the same presses, order and
    timings. *)

type game_steps = {
  submit : Wire.command -> unit;
      (** Send one input and return once it is done. *)
  race : Wire.command -> (Walk_screen.t -> bool) -> Walk_screen.t option;
      (** Send one input and watch incoming frames until the predicate holds
          (cancelling the input) or the input finishes. *)
  read_screen : unit -> Walk_screen.t;  (** Read the screen. *)
  log : string -> unit;  (** A line for the log and the watch page. *)
  log_detail : string -> unit;  (** A line for the log alone. *)
}
(** What a walk reads and does in the game. *)

val play_legs :
  game_steps ->
  walk_only:bool ->
  Plza_rules.Walk_args.move ->
  (unit, Engine_run.Failure.cause) result
(** Every leg as timed; fails only on a tilt that cannot be sent. *)

val play_legs_but_last_walk :
  game_steps ->
  walk_only:bool ->
  Plza_rules.Walk_args.move ->
  (unit, Engine_run.Failure.cause) result
(** Every leg but the last one's walk (its facing, or its L when steered). *)

val last_leg_command :
  walk_only:bool ->
  Plza_rules.Walk_args.move ->
  int ->
  (Wire.command, Engine_run.Failure.cause) result
(** Builds one continuous stick-hold command for [duration_ms] of the last leg,
    at its angle when steered or straight ahead otherwise. *)

val hold_last_leg :
  game_steps ->
  walk_only:bool ->
  Plza_rules.Walk_args.move ->
  int ->
  (unit, Engine_run.Failure.cause) result
(** One slice of that many ms of the last leg, run at its angle when steered,
    else straight on. *)
