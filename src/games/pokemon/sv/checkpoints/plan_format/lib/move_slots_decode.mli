(** A battle event's move slots, read from a plan: the order a battler tries its
    moves in, past those the game refuses. *)

val move_slots : where:string -> Json_field.obj -> (int list, string) result
(** [moves]: distinct slots 0 to 3, at least one; absent,
    {!Sv_rules.Action.default_move_slots}. [where] is the prefix of the args'
    fields (["f: checkpoint.events[2].args."]). *)
