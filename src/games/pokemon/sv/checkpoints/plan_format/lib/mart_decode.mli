(** A [mart] event's args, read from a plan: [badges] (picks the stock of
    [src/games/pokemon/sv/mart_stock/pokecenter_stock.json]), [items] (each an
    [item] the stock sells and a [quantity]) and an optional [budget], as FRLG's
    [mart] writes its items and budget. *)

val mart : where:string -> Json_field.obj -> (Sv_rules.Action.t, string) result
(** The order the args ask of the stock; [Error] on a malformed field or an
    order the stock refuses ([Sv_mart_stock.Mart_stock.order]). [where] is the
    prefix of the args' fields (["f: checkpoint.events[2].args."]). *)
