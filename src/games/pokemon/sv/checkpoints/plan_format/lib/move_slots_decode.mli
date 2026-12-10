(** A battle event's move slots, read from a plan: the order a battler tries its
    moves in, past those the game refuses. Each list holds distinct slots 0 to
    3, at least one. [where] is the prefix of the args' fields
    (["f: checkpoint.events[2].args."]). *)

val move_slots : where:string -> Json_field.obj -> (int list, string) result
(** [moves]; absent, {!Sv_rules.Action.default_move_slots}. *)

val partner_move_slots :
  where:string -> Json_field.obj -> (int list option, string) result
(** [partner_moves], a double's partner's own slots before [moves]; absent,
    [None] (the partner takes [moves]). *)

val wild_move : where:string -> Json_field.obj -> (int option, string) result
(** A walk's [wild_move] ({!Walk_decode}): the slot a wild battle on the walk
    fights with first; absent, [None] (the cursor's move). *)
