(** Run options for [frlg.supplies]: how many of each item its Marts sell it,
    keyed by the item's slug as {!Frlg_actions.Mart_plan.apply_options} reads
    them. [frlg.supplies] adds the Fly slot. *)

val options : Run_options.declared list
(** The Retro Mail and Super Repels, and the battle medicine, Supplies buys. *)
