(** The Pokémon Center shop's stock by Gym badges held
    ([src/games/pokemon/sv/mart_stock/pokecenter_stock.json]), and a plan's
    [mart] lines turned into {!Sv_rules.Mart_order}: each item's row and price,
    each line cut to the budget by {!Shop_order.cut}, as FRLG's. The fork's Mass
    Purchase (Programs/General/PokemonSV_MassPurchase.cpp) has no stock: it buys
    a count of rows from wherever the cursor is. *)

type stock_item = Shop_order.stock_item = { item : string; price : int }
(** {!Shop_order.stock_item}: one row of a shop's list. *)

type t
(** The table: one stock per badge count it was read at. *)

val format : string
(** ["gamepilot-sv-mart-stock/1"]. *)

val asset : string
(** The table's path from the repository's root. *)

val parse : source:string -> Yojson.Safe.t -> (t, string) result
(** An error names [source] and the field. *)

val load : unit -> (t, string) result
(** {!asset}, read once. *)

val stock : t -> badges:int -> (stock_item list, string) result
(** The list with [badges] badges: the entry with the most badges up to
    [badges]. An error when there is none. *)

type line = Shop_order.line = { line_item : string; quantity : int }
(** {!Shop_order.line}: a plan's [{"item": ..., "quantity": ...}]. *)

val order :
  stock_item list ->
  badges:int ->
  budget:int option ->
  line list ->
  (Sv_rules.Mart_order.t, string) result
(** Each line's row and price from the stock, in the plan's order, cut to what
    is left of [budget] (a line the budget covers none of is left out). An error
    names an item the stock does not sell, a quantity out of 1 to
    {!Sv_rules.Mart_order.max_quantity}, a negative budget, or no lines. *)
