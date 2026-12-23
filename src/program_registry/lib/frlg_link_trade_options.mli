(** Options and program descriptor for [frlg.link_trade]. *)

val options : Run_options.declared list
(** Declared options for [frlg.link_trade]
    ({!Frlg_actions.Link_trade_options.decls}). *)

val program : game:Descriptor.game -> Descriptor.t
(** Constructs the [frlg.link_trade] 2-console program descriptor. *)
