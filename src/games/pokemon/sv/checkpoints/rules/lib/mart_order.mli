(** What a plan's [mart] buys at a Pokémon Center's shop counter: each line's
    row on the shop's list, the item, how many and its price, worked out from
    the shop's stock ([Sv_mart_stock]) when the plan is read. The buying is the
    fork's Mass Purchase (Programs/General/PokemonSV_MassPurchase.cpp), which
    buys row by row from the cursor; this names the rows. *)

type buy = Shop_order.buy = {
  row : int;  (** The item's row on the shop's list, from 0 at the top. *)
  item : string;  (** The item's slug, as the stock names it. *)
  quantity : int;  (** How many, 1 to {!max_quantity}. *)
  price : int;  (** One item's price. *)
}
(** {!Shop_order.buy}: an item bought in one go from its row. *)

type t = {
  badges : int;  (** The Gym badges the stock was picked for. *)
  budget : int option;  (** The most the trip may spend, when the plan says. *)
  buys : buy list;  (** In the plan's order, each cut to the budget. *)
}
(** The whole order, as the plan's [mart] reads with the stock. *)

val max_quantity : int
(** 999: the fork's largest quantity. *)

val cost : buy -> int
(** [quantity * price]. *)

val to_string : t -> string
(** ["mart (3 badges): 6 super-potion (row 2, $4200); 4 full-heal (row 5,
     $1600)"], with [", budget $N"] after the badges when there is one;
    ["nothing"] for no buys. *)
