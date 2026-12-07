(** A ["mart_sell"] action, facing a Mart's clerk: SELL, one item sold from the
    bag, then back to the overworld. Not in the fork, which only buys
    (Programs/AutoStory/PokemonFRLG_AutoStoryMart); the clerk's waits are
    {!Mart}'s, the bag is read as {!Bag_items} reads it, and the quantity and
    price as the BUY list's ({!Mart.quantity_and_confirm}). The item's count is
    read before and after: it must drop by what was sold. *)

type t = { item : string; quantity : int; keep : int }
(** The args: ["item"] (a slug, e.g. ["rare-candy"]), ["quantity"] (the most to
    sell, 1 to {!Mart_plan.max_quantity}) and ["keep"] (how many stay in the
    bag, default 0). *)

val of_args : where:string -> Json_field.obj -> (t, string) result
(** An error names the field. *)

val to_sell : count:int -> t -> int
(** How many go: [quantity], or fewer so that [keep] stay; 0 when the bag holds
    no more than [keep]. *)

val describe : t -> string
(** ["sell up to 47 rare-candy, keep 37"]. *)

val apply_options : Run_options.t -> t -> t
(** The program's [sell-<item>] and [keep-<item>] options (e.g.
    [--options sell-rare-candy=30]) in place of the plan's quantity and keep. *)

val run : log:(string -> unit) -> t -> unit
(** Nothing, not even a word to the clerk, when an option sets [quantity] to 0.
    Raises {!Menu_input.Action_failed}: [mart_no_clerk], [mart_no_bag],
    [mart_sell_unread], [mart_no_quantity], [mart_no_confirm], [mart_not_back],
    [mart_not_sold], or {!Bag_items}'s failures. *)
