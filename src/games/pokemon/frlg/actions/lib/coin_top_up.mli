(** The [buy_coins] action: the coins clerk's purchase ({!Game_corner}), then,
    for an [up_to] the clerk's 50s cannot reach (the Coin Case holds
    {!Game_corner.max_coins}, 9,999, and the clerk sells no 50 from 9,950),
    1-coin spins at the slot machine below the clerk ({!Slot_machine}) until the
    count is one under a 50 short of the cap (9,949), and one more 50. A spin
    that wins moves the count anywhere up to 9,999, so the count is read after
    each batch of at most {!spin_batch} spins, {!max_spins} spins in all. New
    here: the fork buys coins only. *)

val spin_batch : int
(** 10: the most spins between two reads of the Coin Case. *)

val max_spins : int
(** 150: spins in all before [coins_slots_short]. *)

val batch_spins : held:int -> int -> int
(** The next batch: {!slot_spins}, at most {!spin_batch}; 0 once 50s reach the
    total. *)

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
(** A fixed [Coins] is bought once; an [Up_to] buys and plays until it is met.
    [Ok] the coins held after, or [coins_slots_short] when {!max_spins} spins
    leave an [up_to] unreached. *)

val buy_coins : log:(string -> unit) -> Game_corner.purchase -> unit
(** {!fill} on the game, facing the coins clerk; ends there. *)
