(** The [buy_coins] action: the coins clerk's purchase ({!Game_corner}), then,
    for an [up_to] the clerk's 50s cannot reach (the Coin Case holds
    {!Game_corner.max_coins}, 9,999, and the clerk sells no 50 from 9,950),
    1-coin spins at the slot machine below the clerk ({!Slot_machine}) until the
    count is one under a 50 short of the cap (9,949), and one more 50. A spin
    that wins moves the count anywhere up to 9,999, so the count is read after
    each round and the round repeated, {!max_slot_rounds} at most. New here: the
    fork buys coins only. *)

val max_slot_rounds : int
(** 5: slot rounds before [coins_slots_short]. *)

val slot_spins : held:int -> int -> int
(** The fewest losing 1-coin spins after which 50s make [held] up to the total
    exactly: [(held - total) mod 50], 0 to 49. The clerk's lots (50 or 500)
    never change the count mod 50, so no buy order needs fewer: from 9,780,
    buying first (to 9,980) or last, 31 spins reach 9,949. *)

type game_steps = {
  read_coins : unit -> int;  (** The Coin Case's count. *)
  buy : before:int -> int -> unit;
      (** Facing the clerk: that many coins bought, [before] held. *)
  play_slots : spins:int -> unit;
      (** From facing the clerk: down to the slot machine, that many 1-coin
          spins, back facing the clerk. *)
  log : string -> unit;
}
(** Game reads and actions {!fill} uses. *)

val fill :
  game_steps ->
  Game_corner.purchase ->
  (int, Pokemon_engine.Failure.cause) result
(** Buys and plays until the purchase is met: [Ok] the coins held after, or
    [coins_slots_short] when {!max_slot_rounds} rounds leave an [up_to]
    unreached. *)

val buy_coins : log:(string -> unit) -> Game_corner.purchase -> unit
(** {!fill} on the game, facing the coins clerk; ends there. *)
