(** The BUY list's purchases, checked against what the game shows: the money in
    the MONEY box read before the first purchase and after each one, and the
    quantity box read and tapped until it shows the line's quantity. New, not in
    the fork: its ConsoleMartActions
    (Programs/AutoStory/PokemonFRLG_AutoStoryMart) types each quantity blind and
    never reads the money, so a dropped tap or a quantity the game capped at
    what the money buys went by as bought. *)

type game_steps = {
  read_money : unit -> int option;
      (** The MONEY box's amount, read twice alike; [None] when it does not. *)
  read_quantity : unit -> int option;
      (** The quantity box's ["×NN"]; [None] while no box shows. *)
  ask_how_many : cursor:int -> row:int -> unit;
      (** From the list's row [cursor], the cursor moved to [row] and A until
          the clerk asks how many. *)
  tap : Wire.button -> unit;  (** One D-pad tap on the quantity box. *)
  confirm : string -> unit;
      (** The price's Yes/No answered YES for the item, then back to the list.
      *)
  wait : int -> unit;
  now_ms : unit -> float;
  log : string -> unit;
}
(** What buying reads and does on the Mart's screens. *)

val short_of_money :
  money:int ->
  Shop_order.buy list ->
  (unit, Pokemon_engine.Failure.cause) result
(** [Error mart_short_of_money] ("need $X, have $Y"), one that repeats, when the
    buys cost more than [money]. *)

val most : money:int -> price:int -> int
(** The quantity box's most: what [money] buys at [price], at most
    {!Mart_plan.max_quantity} (pokefirered shop.c caps the box at what the
    player can afford). *)

val quantity_timeout_ms : int
(** How long the quantity box may take to read after the clerk asks: 5 s, the
    fork's 2.5 s wait for it with room. *)

val tap_settle_ms : int
(** How long a tap may take to change the box before it counts as dropped and is
    tapped again: 800 ms. *)

val max_taps : int
(** Taps one quantity may take, dropped ones included: 40, twice the most
    {!Quantity_box.next_press} needs to reach 99. *)

val set_quantity :
  game_steps ->
  target:int ->
  most:int ->
  (unit, Pokemon_engine.Failure.cause) result
(** With the quantity box up: {!Quantity_box.next_press} taps, each awaited
    until the box changes, until it reads [target] twice.
    [Error mart_quantity_unread] when the box does not read, [mart_quantity]
    when it stays off [target] after {!max_taps}. *)

val buy_all :
  game_steps ->
  Shop_order.buy list ->
  (unit, Pokemon_engine.Failure.cause) result
(** On the BUY list with its cursor on the top row: the money read, then
    {!short_of_money} checked before any purchase, then each buy in order: its
    quantity set, confirmed, and the money read again until it dropped by the
    buy's cost, logged as bought only then. Fails as [mart_money_unread],
    [mart_short_of_money], {!set_quantity}'s causes, or [mart_not_paid] when the
    money did not drop by the cost. *)
