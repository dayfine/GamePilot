(** A ["mart"] action's plan and presses, worked out before the clerk is talked
    to. Stocks come from [src/games/pokemon/frlg/assets/kanto_mart_stocks.json]
    (made from pokefirered). Ported from the fork's AutoStory Mart
    (Programs/AutoStory/PokemonFRLG_AutoStoryMart), with a budget in place of
    its affordability check.

    The BUY list is the Mart's stock in order, then CANCEL; the cursor starts on
    the top row and stays on the row bought. The quantity box ({!Quantity_box})
    starts at 1: UP adds one, RIGHT adds ten, at most {!max_quantity}. *)

type stock_item = Shop_order.stock_item = { item : string; price : int }
(** {!Shop_order.stock_item}: one row of the BUY list. *)

type stocks

val empty : stocks
(** No Mart: every map is unknown. *)

val asset : string
val parse : Yojson.Safe.t -> (stocks, string) result

val load : unit -> (stocks, string) result
(** The table, found from the working directory and read once. *)

val stock : stocks -> string -> stock_item list option
(** A Mart's stock by its map's name, then a space and the ["clerk"] for a map's
    second clerk (["CeladonCity_DepartmentStore_5F vitamins"]). *)

type line = Shop_order.line = { line_item : string; quantity : int }
(** {!Shop_order.line}: one of the args' ["items"]. *)

type t = { map : string; lines : line list; budget : int option }
(** The args: ["map"] and an optional ["clerk"] (a Mart of the table, {!stock}'s
    name of it as [map]), ["items"] (each an ["item"] the Mart sells and a
    ["quantity"], 1 to {!max_quantity}) and an optional ["budget"]: the most
    money the trip may spend. *)

val max_quantity : int
(** 99. *)

val split_quantity : int -> int list
(** Splits a total quantity [n >= 0] into purchase lines of at most
    {!max_quantity}, avoiding a trailing 1 when splitting (e.g. [100] ->
    [[50; 50]], [101] -> [[50; 51]], [0] -> [[]]). *)

val apply_options : Run_options.t -> t -> t
(** Replaces the quantities of any item whose slug is given as an integer option
    in [options], splitting totals above {!max_quantity} via {!split_quantity}
    and dropping items set to [0]. *)

val of_args : stocks -> where:string -> Json_field.obj -> (t, string) result
(** An error names the field. *)

type buy = Shop_order.buy = {
  row : int;
  item : string;
  quantity : int;
  price : int;
}
(** {!Shop_order.buy}; [row]: the item's row on the BUY list, from 0. *)

val buys : stock_item list -> t -> buy list
(** The lines in order with their rows and prices, cut to the budget by
    {!Shop_order.cut}. A line the stock does not sell is left out ({!of_args}
    refuses one). *)

val quantity_presses : int -> int * int
(** {!Quantity_box.presses_from_one}: [(right, up)] from 1 to the quantity. *)

val buys_to_string : buy list -> string
(** {!Shop_order.buys_to_string}. *)
