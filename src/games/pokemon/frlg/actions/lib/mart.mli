(** A ["mart"] action, facing a Mart's clerk: BUY, each line bought, then back
    to the overworld. Ported from the fork's ConsoleMartActions
    (Programs/AutoStory/PokemonFRLG_AutoStoryMart), waiting on readers (the text
    box, the money box, the Yes/No) where it waits by time. The cursor moves to
    an item's row by count: no reader names a BUY list row. Unlike the fork, the
    purchases are checked by reading the money and the quantity box
    ({!Mart_buy}, {!Frlg_text.Mart_lines}). *)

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
(** SELL's quantity, typed blind (its box has no reader yet), the price
    confirmed, then A until [back] reads. Raises {!Menu_input.Action_failed}:
    [mart_no_quantity], [mart_no_confirm], [mart_not_back]. *)

val run :
  log:(string -> unit) -> Mart_plan.stock_item list -> Mart_plan.t -> unit
(** Raises {!Menu_input.Action_failed}: [mart_no_clerk], [mart_no_buy_list],
    [mart_no_quantity], [mart_no_confirm], [mart_not_back], or a
    {!Mart_buy.buy_all} cause ([mart_money_unread], [mart_short_of_money],
    [mart_quantity_unread], [mart_quantity], [mart_not_paid]). *)
