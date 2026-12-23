(** Pure trade planner and schedule for [frlg.link_trade].

    Compiles [--options] into an ordered list of 1-based party slot pairs
    [(left_slot, right_slot)] for straight swaps, cyclic touch-trades ([k + 1]
    trades, or [k] left open, instead of [2k]), or round-trip pair swaps. *)

type pair = {
  left_slot : int;  (** 1-based party slot on the left console (1..6). *)
  right_slot : int;  (** 1-based party slot on the right console (1..6). *)
}
(** One trade step pairing a left party slot with a right party slot. *)

(** Which trade schedule mode was planned. *)
type mode =
  | Straight  (** Execute each pair once as a one-way swap. *)
  | Cyclic_touch_trade
      (** Rotate [k] left slots through one right slot: [k + 1] trades, or [k]
          with the cycle left open. *)
  | Round_trip_pairs
      (** Trade disjoint pairs out and back in [2k] trades so each returns. *)

type t = {
  mode : mode;  (** Trade schedule mode. *)
  allow_evolution : bool;
      (** Whether trade evolutions are allowed to finish. *)
  steps : pair list;  (** Ordered slot pairs to execute at the Trade Table. *)
}
(** Validated trade schedule and evolution policy. *)

val min_slot : int
(** Lowest valid 1-based party slot ([1]). *)

val max_slot : int
(** Highest valid 1-based party slot ([6]). *)

val option_decls : Run_options.declared list
(** Declared [--options] keys accepted by [frlg.link_trade]. *)

val straight : ?allow_evolution:bool -> pair list -> (t, string) result
(** Builds a straight one-way swap schedule from explicit slot pairs. *)

val cyclic_touch_trade :
  ?allow_evolution:bool ->
  ?close_cycle:bool ->
  slots:int list ->
  receiver_slot:int ->
  unit ->
  (t, string) result
(** Builds a [k + 1] cyclic touch-trade schedule rotating [slots] through
    [receiver_slot]; with [close_cycle = false] (default [true]) the [k] trades
    alone, leaving the last slot's Pokémon on the right and the receiver's on
    the left. Rejects empty, out-of-range, or duplicate slots. *)

val round_trip_pairs : ?allow_evolution:bool -> pair list -> (t, string) result
(** Builds a touch-trade schedule from explicit pairs: [2k] round-trip for
    disjoint pairs, or [k + 1] cyclic closure when all pairs share one receiver
    slot with distinct left slots. *)

val of_run_options : Run_options.t -> (t, string) result
(** Parses and validates a {!t} from checked {!Run_options.t}. *)

val of_raw_options : (string * string) list -> (t, string) result
(** Checks raw [(key, value)] pairs against {!option_decls} and builds a {!t}.
*)
