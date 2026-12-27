(** A walk's stick moves cut to a time ({!Sv_rules.Walk_args.stick_move}).
    GamePilot's own. *)

val still : int -> Sv_rules.Walk_args.stick_move
(** Both sticks let go for so many ms. *)

val total_ms : Sv_rules.Walk_args.stick_move list -> int
(** The moves' holds, summed. *)

val last :
  hold_ms:int ->
  Sv_rules.Walk_args.stick_move list ->
  Sv_rules.Walk_args.stick_move list
(** The last [hold_ms] of the moves, or all of them: those before dropped, the
    one the cut falls in shortened to its rest. *)

val first :
  hold_ms:int ->
  Sv_rules.Walk_args.stick_move list ->
  Sv_rules.Walk_args.stick_move list
(** The first [hold_ms] of the moves, or all of them. *)
