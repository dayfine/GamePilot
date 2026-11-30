(** A ["mart_sell"] action, facing a Mart's clerk: SELL, one item sold from the
    bag, then back to the overworld. Not in the fork, which only buys
    (Programs/AutoStory/PokemonFRLG_AutoStoryMart); the clerk's waits are
    {!Mart}'s, the bag is found and read as {!Bag_items} reads it, and the
    quantity box takes the BUY list's taps ({!Mart_plan.quantity_presses}).

    - A to the clerk, DOWN to SELL once the menu takes presses, A: the bag.
    - The item's pocket, its count read, the cursor onto it.
    - A, the quantity typed after {!Mart.how_many_wait_ms}, A, YES to the price,
      A until the bag is back.
    - The count read again: it must have dropped by what was sold.
    - B until the bag and the clerk's menu are gone, then the talk settle. *)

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

val run : log:(string -> unit) -> t -> unit
(** Raises {!Menu_input.Action_failed}: [mart_no_clerk], [mart_no_bag],
    [mart_sell_unread] (the count did not read), [mart_no_quantity],
    [mart_no_confirm], [mart_not_back], [mart_not_sold], or {!Bag_items}'s
    failures. *)
