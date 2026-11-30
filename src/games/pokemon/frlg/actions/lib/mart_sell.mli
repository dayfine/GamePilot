(** A ["mart_sell"] action, facing a Mart's clerk: SELL, one item sold from the
    bag, then back to the overworld. Not in the fork, which only buys
    (Programs/AutoStory/PokemonFRLG_AutoStoryMart); the clerk's waits are
    {!Mart}'s, the bag is found and read as {!Bag_items} reads it, and the
    quantity, price and way back are the BUY list's
    ({!Mart.quantity_and_confirm}).

    - A to the clerk, DOWN to SELL once the menu takes presses, A: the bag.
    - The item's pocket, its count read, the cursor onto it.
    - The quantity, YES to the price, and back to the bag
      ({!Mart.quantity_and_confirm}).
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

val apply_options : Run_options.t -> t -> t
(** The program's [sell-<item>] and [keep-<item>] options (e.g.
    [--options sell-rare-candy=30]) in place of the plan's quantity and keep. *)

val run : log:(string -> unit) -> t -> unit
(** Nothing, not even a word to the clerk, when [quantity] is 0 (an option's 0:
    the plan's is 1 or more). Raises {!Menu_input.Action_failed}:
    [mart_no_clerk], [mart_no_bag], [mart_sell_unread] (the count did not read),
    [mart_no_quantity], [mart_no_confirm], [mart_not_back], [mart_not_sold], or
    {!Bag_items}'s failures. *)
