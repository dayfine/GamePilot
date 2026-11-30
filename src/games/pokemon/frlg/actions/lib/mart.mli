(** A ["mart"] action, facing a Mart's clerk: BUY, each line bought, then back
    to the overworld. Ported from the fork's ConsoleMartActions
    (Programs/AutoStory/PokemonFRLG_AutoStoryMart), waiting on readers where it
    waits by time:

    - A to the clerk, then A on BUY once the text box shows and
      {!clerk_menu_wait_ms} has passed (BUY is on top), and the same wait before
      the list takes the cursor.
    - The BUY list: its money box ({!Frlg_readers.Money_box}).
    - Per line: the cursor moved to the item's row (counted: no reader names a
      BUY list row yet), A, the quantity typed after {!how_many_wait_ms} ("How
      many?" drops presses while it prints; no reader for the quantity box), A,
      then A on the Yes/No once it shows and A on "Here you are!" until the list
      is back.
    - B until the money box is gone, then the talk settle. *)

val clerk_menu_wait_ms : int
(** 2000, the fork's wait after the A to the clerk and after the A on BUY. *)

val how_many_wait_ms : int
(** 2500, the fork's measured wait. *)

val quantity_and_confirm :
  back:(Effects.measurements -> bool) ->
  back_name:string ->
  string ->
  int ->
  unit
(** With the cursor on an item of the BUY list or the SELL bag: A until the
    quantity box shows, the quantity typed after {!how_many_wait_ms}, A until
    the price's Yes/No shows, YES, then A until the [back] screen reads. Both
    A's are pressed until their screen shows, as both have been dropped. Raises
    {!Menu_input.Action_failed}: [mart_no_quantity], [mart_no_confirm],
    [mart_not_back]. *)

val run :
  log:(string -> unit) -> Mart_plan.stock_item list -> Mart_plan.t -> unit
(** Raises {!Menu_input.Action_failed}: [mart_no_clerk], [mart_no_buy_list],
    [mart_no_confirm], [mart_not_back]. *)
