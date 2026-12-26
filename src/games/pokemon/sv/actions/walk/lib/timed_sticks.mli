(** A walk's ["timed_sticks"] ({!Sv_rules.Walk_args.Timed_sticks}) whose walk
    names a [wild_move] or a [wild], unless it dodges Pokémon ({!Dodge_sticks}):
    one batch raced against a wild battle's action menu, never the minimap. The
    battle is met as the walk's [wild] says, the camera turned back to its
    heading before the cut (the moves are camera-relative), and the moves left
    sent. A piece with neither goes out blind. The fork
    (PokemonSV_AutoStory_Segment_30.cpp) stops its sequence when the minimap
    goes and fails if it never does; resuming after a battle is ours. *)

type cut = {
  at_ms : float;
      (** Daemon time of the first frame off the overworld before the battle
          menu showed (the menu's own frame when none was). *)
  heading_deg : float option;
      (** The camera's heading on the last overworld frame seen in the piece. *)
}
(** Where a wild battle cut into the piece. *)

type game_steps = {
  race_until_battle : Wire.command list -> cut option;
      (** Send the batch, stopping on the first frame the battle's action menu
          shows: [Some] the cut, [None] when the batch ran out. *)
  check_interrupt :
    unit -> (Map_walk.interrupt, Engine_run.Failure.cause) result;
      (** The battle on screen met as the walk's [wild] says, as a route walk
          checks it ({!Walk_wild_battle.check_interrupt}). *)
  face_heading : (float -> (unit, Engine_run.Failure.cause) result) option;
      (** Turn the camera to a compass heading; [None] when the walk goes on
          with no turn back ([Flee_and_go]). *)
  now : unit -> float;  (** The daemon's clock, ms. *)
  failed : string -> string -> Engine_run.Failure.cause;
      (** A failure of that kind with that text, as the walk words it. *)
  log : string -> unit;
}
(** What a timed sticks piece reads and does in the game. *)

val total_ms : Sv_rules.Walk_args.stick_move list -> int
(** The moves' holds, summed: the piece's time. *)

val last :
  hold_ms:int ->
  Sv_rules.Walk_args.stick_move list ->
  Sv_rules.Walk_args.stick_move list
(** The last [hold_ms] of the moves: those before dropped, the one the cut falls
    in shortened to its rest. *)

val first :
  int ->
  Sv_rules.Walk_args.stick_move list ->
  Sv_rules.Walk_args.stick_move list
(** The first so many ms of the moves, or all of them. *)

val no_talk :
  failed:(string -> string -> Engine_run.Failure.cause) ->
  (unit -> (Map_walk.interrupt, Engine_run.Failure.cause) result) ->
  unit ->
  (Map_walk.interrupt, Engine_run.Failure.cause) result
(** A [check_interrupt] for moves that meet no talk: one it finds fails them,
    [unexpected_dialog]. *)

val turn_back :
  game_steps -> float option -> (unit, Engine_run.Failure.cause) result
(** The camera turned back to this heading after a battle, where the walk does
    so; [direction_unread] when it was not read. *)

val play :
  ?no_dialog:bool ->
  game_steps ->
  Sv_rules.Walk_args.stick_move list ->
  (unit, Engine_run.Failure.cause) result
(** The moves, resumed after each wild battle for the time left. [Ok] at a talk
    or the walk's own battle (the next leg sees it); with [no_dialog] a talk
    fails them, [unexpected_dialog]. [direction_unread], [leg_interrupted] after
    3 resumes, [stick_refused] for a stick the daemon would refuse. *)
