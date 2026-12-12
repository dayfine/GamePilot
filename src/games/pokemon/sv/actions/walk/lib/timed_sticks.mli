(** A walk's ["timed_sticks"] ({!Sv_rules.Walk_args.Timed_sticks}) as
    {!Timed_hold.hold} sends it: the moves back to back in one batch, with no
    rest between. The batch stops when the minimap, once seen, goes; after a
    wild battle (fought with the walk's [wild_move], the camera turned back to
    its heading on the last overworld frame) only the moves left are sent, the
    cut move split at the cut; a talk or a scene ends the piece. GamePilot's
    own: the fork's recorded sequences (PokemonSV_AutoStory_Segment_30.cpp) run
    blind. *)

val total_ms : Sv_rules.Walk_args.stick_move list -> int
(** The moves' holds, summed: the piece's time. *)

val last :
  hold_ms:int ->
  Sv_rules.Walk_args.stick_move list ->
  Sv_rules.Walk_args.stick_move list
(** The last [hold_ms] of the moves: those before dropped, the one the cut falls
    in shortened to its rest. *)

val send :
  Sv_rules.Walk_args.stick_move list ->
  Sv_actions.Story_input.submit ->
  hold_ms:int ->
  unit
(** {!last}'s moves in one batch, each held with no release after; nothing when
    no move is left to hold. *)
