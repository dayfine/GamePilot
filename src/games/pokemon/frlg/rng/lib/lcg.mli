(** The Gen 3 linear congruential generator FRLG draws every roll from:
    [s' = s * 0x41c64e6d + 0x6073 mod 2^32].

    Port of [increment_internal_rng_state] in the fork's
    [Pokemon/Pokemon_AdvRng.cpp]; {!jump} is new (O(log n), same state as the
    C++'s steps). A 32-bit state is an OCaml [int] from 0 to 2{^ 32} - 1.

    Gen 3 games share this LCRNG but seed differently: a second Gen 3 game would
    move it to [pokemon/gen3/rng]. *)

val next : int -> int
(** One step. *)

val jump : int -> int -> int
(** [jump state n] is [state] after [n >= 0] steps. *)
