(** One semantic move of a walk's ["segments"], lowered directly to
    {!Sv_rules.Walk_args.stick_move} values for [Timed_sticks]. *)

val decode :
  where:string ->
  int ->
  Yojson.Safe.t ->
  (Sv_rules.Walk_args.stick_move list, string) result
(** Item [idx] of ["segments"]: [walk_ms], [back_ms], [turn_deg] (with optional
    [walk]), or [pitch] (["low"] or ["level"]). *)

val decode_list :
  where:string ->
  Yojson.Safe.t list ->
  (Sv_rules.Walk_args.stick_move list, string) result
(** Decodes and flattens every item of a ["segments"] JSON list. *)
