(** Shared [--options] declarations for [frlg.link_trade], used by both the
    program registry and {!Frlg_link_trade.Trade_plan}. *)

val min_slot : int
(** Lowest valid 1-based party slot ([1]). *)

val max_slot : int
(** Highest valid 1-based party slot ([6]). *)

val decls : Run_options.declared list
(** Declared [--options] keys accepted by [frlg.link_trade]: [pairs], [slots],
    [receiver_slot], [touch_trade], [close_cycle], [allow_evolution], [start],
    [save_at_desk], [town] and [stop_at]. *)
