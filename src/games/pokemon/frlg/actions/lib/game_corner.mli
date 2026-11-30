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
      (** Enough 50s that the Coin Case holds at least this many (1 to
          {!max_coins}), counting the coins it holds; none when it does. *)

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

val prize_slot_of_args : where:string -> Json_field.obj -> (int, string) result
(** ["slot"]: the prize's row from 0. *)

val choice_wait_ms : int
(** 1800: the choice box showing after its page. *)

val bought : before:int -> coins:int -> after:int -> bool
(** Whether the Coin Case's count rose by at least the coins bought. *)

val buy_coins : log:(string -> unit) -> purchase -> unit
(** Facing the coins clerk: the Coin Case read ({!Coin_case.read}) and the coins
    to buy worked out ({!to_buy}; none, nothing more). Then the money read
    ({!Trainer_card_money.read}), failing as [coins_no_money] when it does not
    pay for all of them rather than buying fewer; per batch A, the welcome page
    turned, the batch chosen, the talk settle; then the Coin Case read again.
    The fork reads neither count; GamePilot's own checks, since the clerk's "not
    enough money" otherwise passed unnoticed (console B, 2026-11-30). Fails as
    [coins_no_clerk], [coins_unread], [money_unread], [coins_no_money],
    [coins_not_bought], or as the readers fail. *)

val redeem_prize_mon : log:(string -> unit) -> int -> unit
(** Facing the Pokémon prize clerk: A, the page turned after {!choice_wait_ms}
    (his blue arrow has no reader; the fork turns it by time too), the prize's
    row, A and {!prize_question_wait_ms} (the list lingers under the question),
    YES, then the talk settle (whose B declines a nickname). Fails as
    [prize_no_clerk] or [prize_no_question]. *)

val prize_question_wait_ms : int
(** 1200, the fork's wait after A on the prize: the prize list stays up until
    the question has printed. *)
