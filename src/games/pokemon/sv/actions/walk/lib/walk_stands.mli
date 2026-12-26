(** The moves a planned walk stands still in after its runs: they are played
    once its line has ended, where nothing leads it back. GamePilot's own. *)

val runs_then_stands :
  Dodge_walk.setup ->
  Sv_rules.Walk_args.stick_move list ->
  Dodge_walk.setup * Sv_rules.Walk_args.stick_move list
(** The setup for these moves, and those of them it runs first; every one for a
    walk that is not planned. *)
