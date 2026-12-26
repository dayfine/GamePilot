(** The moves a planned walk stands still in after its runs: they are played
    once its line has ended, where nothing leads it back. GamePilot's own. *)

val stands : Sv_rules.Walk_args.stick_move -> bool
(** Whether the left stick is let go. *)

val runs_then_stands :
  Dodge_walk.setup ->
  Sv_rules.Walk_args.stick_move list ->
  Dodge_walk.setup * Sv_rules.Walk_args.stick_move list
(** The setup for these moves, and those of them it runs first; every one for a
    walk that is not planned. *)

val then_waits :
  Dodge_walk.setup ->
  Sv_rules.Walk_args.stick_move list ->
  Dodge_walk.setup * Sv_rules.Walk_args.stick_move list
(** For a walk that asks its way: it stands after these moves, and still asks,
    for a minute. *)

val after_flee :
  Dodge_walk.setup ->
  Sv_rules.Walk_args.stick_move list ->
  left:int ->
  Dodge_walk.setup * Sv_rules.Walk_args.stick_move list
(** The same for the last [left] ms of the moves a battle cut, and straight
    ahead for what they lack of a second: off the spot at once. *)
