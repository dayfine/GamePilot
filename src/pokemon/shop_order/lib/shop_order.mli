(** A shop order, as every Pokémon game's shop list takes it: the plan's lines
    looked up in the shop's stock (each item's row and price) and cut, line by
    line, to the money a trip may spend. Each game keeps its own stock (which
    items its shops sell, at what price, from which badge count or town), how it
    reads the shop's screens and the buttons that buy. Ported from FRLG's Mart
    plan, which ports the fork's AutoStory Mart
    (Programs/AutoStory/PokemonFRLG_AutoStoryMart) with a budget in place of its
    affordability check. *)

type stock_item = { item : string; price : int }
(** One row of a shop's list: the item's slug and its price. *)

type line = { line_item : string; quantity : int }
(** A plan's [{"item": ..., "quantity": ...}]. *)

type buy = {
  row : int;  (** The item's row on the shop's list, from 0 at the top. *)
  item : string;  (** The item's slug, as the stock names it. *)
  quantity : int;  (** How many. *)
  price : int;  (** One item's price. *)
}
(** One line of the order: an item bought in one go from its row. *)

val cost : buy -> int
(** [quantity * price]. *)

val buy : stock_item list -> line -> buy option
(** The line with its row and price; [None] when the stock does not sell its
    item. *)

val cut : budget:int option -> buy list -> buy list
(** The buys in order, each cut to what is left of [budget]; a buy the budget
    covers none of is left out. [None]: no cut. *)

val buys_to_string : buy list -> string
(** ["2 retro-mail (row 1, $100)"], joined by ["; "]; ["nothing"] when empty. *)
