(** Celadon's Game Corner, ported from the fork's Mail Glitch actions
    (Programs/MailGlitch/PokemonFRLG_MailGlitchActions: [run_buy_coins()],
    [run_redeem_prize_mon()]). The clerks' choice boxes have no reader yet, so
    each is waited out by the fork's measured {!choice_wait_ms} after the page
    before it; the pages themselves are waited on. *)

val coin_batches : int -> int list
(** The coins clerk sells 50 or 500 at a time ([0]: 50 COINS, [1]: 500 COINS):
    the batches that make up a total, 500s first. The total is a multiple of 50;
    see {!coins_of_args}. *)

(** What a [buy_coins] action buys. *)
type purchase =
  | Coins of int  (** This many, a positive multiple of 50. *)
  | Up_to of int
      (** Enough 50s to reach this many (1 to {!max_coins}) without passing
          {!max_coins}, counting the coins held; none when held or another 50
          would overflow. *)

val max_coins : int
(** 9,999: the Coin Case holds no more. *)

val yen_per_coin : int
(** ¥20: the clerk sells 50 coins for ¥1,000. *)

val coins_of_args : where:string -> Json_field.obj -> (purchase, string) result
(** ["coins"] (a positive multiple of 50) or ["up_to"], not both. *)

val coins_option : string
(** ["coins"]: the program's option ([--options coins=2800]) for how many coins
    an [up_to] purchase fills the Coin Case to, so a run buys only what the dex
    still needs. *)

val coins_declared : Run_options.declared
(** The {!coins_option} as Dex Collection declares it: optional, 1 to
    {!max_coins}. *)

val apply_options : Run_options.t -> purchase -> purchase
(** An [Up_to] with the {!coins_option} in place of the plan's total; a [Coins]
    purchase as written. *)

val to_buy : held:int -> purchase -> int
(** The coins to buy with [held] in the Coin Case. *)

val describe : purchase -> string
(** ["buy 200 coins"], ["buy coins up to 5600"]. *)

val most_yen : purchase -> int
(** The most a purchase can cost, for the pre-flight: [Up_to] priced as if the
    Coin Case were empty. *)

val affordable : money:int -> int -> bool
(** Whether [money] pays for that many coins. *)

val prize_slots : int
(** The prize clerk's Pokémon: 5 (Abra first). *)

val fire_red_prizes : string list
(** The prizes by row on FireRed: Abra, Clefairy, Dratini, Scyther, Porygon
    (LeafGreen's differ). *)

val prize_coins : ?options:Run_options.t -> int -> (string * int) option
(** The prize on that row (from 0) and the coins it costs, by [options]' game
    (LeafGreen has its own; FireRed without). FireRed: Abra 180, Clefairy 500,
    Dratini 2,800, Scyther 5,500, Porygon 9,999 (pret
    CeladonCity_GameCorner_PrizeRoom/scripts.inc). *)

val prize_row : options:Run_options.t -> string -> (int, string) result
(** The species's row (from 0) in the prize list of [options]' game, as
    {!prize_coins}: Dratini is 2 on FireRed and 3 on LeafGreen. [Error] when
    that game's clerk has no such prize. *)

val prize_shortfall : ?options:Run_options.t -> held:int -> int -> string option
(** Why [held] coins don't pay for the prize on that row, or [None] when they do
    (or the row is no prize). For Porygon's 9,999 it says the last coins come
    from the slots: the coins clerk sells none from 9,950. *)

val check_prize_coins :
  ?options:Run_options.t -> log:(string -> unit) -> int -> unit
(** From the overworld facing the prize clerk: the Coin Case read and the claim
    stopped as [prize_too_few_coins] when it can't pay for the prize on that
    row; an unread count is let through. New here: the fork reads no coins. *)

val prize_slot_of_args : where:string -> Json_field.obj -> (int, string) result
(** ["slot"]: the prize's row from 0. *)

val choice_wait_ms : int
(** 1800: the choice box showing after its page. *)

val bought : before:int -> coins:int -> after:int -> bool
(** Whether the Coin Case's count rose by at least the coins bought. *)

val read_coins : log:(string -> unit) -> string -> int
(** The Coin Case's count; fails as [coins_unread], the string saying when
    (["before"], ["after"]) the read was. *)

val buy_counted : log:(string -> unit) -> before:int -> int -> unit
(** Facing the coins clerk with [before] coins held: that many coins (a multiple
    of 50) bought in batches, the money read before and the Coin Case after.
    Fails as [coins_no_clerk], [money_unread], [coins_no_money] or
    [coins_not_bought]. *)

val buy_coins : log:(string -> unit) -> purchase -> unit
(** Facing the coins clerk: the coins {!to_buy} bought in batches, the Coin Case
    and the money read before and the Coin Case after. The fork reads neither
    count. Fails as [coins_no_clerk], [coins_unread], [money_unread],
    [coins_no_money] (rather than buy fewer) or [coins_not_bought]. *)

val redeem_prize_mon : log:(string -> unit) -> int -> unit
(** Facing the Pokémon prize clerk: the prize on this row taken, YES, the
    nickname declined. Fails as [prize_no_clerk] or [prize_no_question]. *)

val prize_question_wait_ms : int
(** 1200, the fork's wait after A on the prize: the prize list stays up until
    the question has printed. *)
