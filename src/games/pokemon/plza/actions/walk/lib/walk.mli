(** A PLZA walk: timed legs of the left stick ({!Plza_rules.Walk_args}), played
    only once the player has free control, and, with an end, the last leg held
    continuously via [race] until the end shows (differing from the fork's 250ms
    stop-start slices so movement stays smooth). Port of
    [PokemonLZA_AutoStoryWalks.cpp] and [PokemonLZA_AutoStoryActionTable.cpp].
*)

type game_steps = Leg_play.game_steps = {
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

type outcome = (unit, Engine_run.Failure.cause) result
(** [Ok], or the walk's failure. *)

val play_legs :
  game_steps -> walk_only:bool -> Plza_rules.Walk_args.move -> outcome
(** Plays every leg as timed. Fails only on a tilt that cannot be sent. *)

val walk_to_end :
  game_steps ->
  walk_only:bool ->
  stop_on_battle:bool ->
  string ->
  Plza_rules.Walk_args.move ->
  until:Plza_rules.Walk_args.until ->
  earliest_end_ms:int ->
  outcome
(** Plays all but the last leg's walk, then holds the last leg continuously via
    [race] until [until] shows ({!Last_leg_end}) or a black fade ends it, the
    leg's time its budget ([walk_no_end]; [walk_no_scene] when control stayed
    free). With [stop_on_battle], the battle HUD on two reads in a row stops it.
*)

val run_event :
  game_steps ->
  walk_only:bool ->
  battle_ahead:bool ->
  string ->
  Plza_rules.Walk_args.t ->
  outcome
(** A walk event: the wait before, {!Free_control_wait.wait}, the heading faced
    ({!Face_heading}) as the fork's walk step does, then {!walk_to_end} with an
    end or {!play_legs} without. With [battle_ahead], the battle HUD before the
    walk or after a failed one is [battle_on_screen]. *)
