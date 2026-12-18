(** The wild target an RNG attempt aims at: of the shiny Pokémon of one species
    a seed table and an advance range offer, the one reached soonest.

    New: the fork's [PokemonFRLG_WildRng.cpp] takes its seed and advance from
    the user; here the program searches the whole table (Method 1), timing each
    hit with {!Rng_timings.sweet_scent} and skipping hits whose timings fail.
    Unlike the fork, it can keep to one advance parity ([advance_parity]), the
    one a console's misses keep landing on ({!Landing_parity}). *)

type t = {
  seed : int;  (** The initial seed, 16 bits, the title screen press sets. *)
  table_delay_ms : int;  (** the seed table's delay for [seed] *)
  advance : int;
      (** The RNG advance after [seed] that Sweet Scent's encounter lands on. *)
  encounter : Wild_encounter.result;
      (** The wild Pokémon that advance gives: species, level, nature, PID. *)
  timings : Rng_timings.t;  (** The waits that reach [seed] and [advance]. *)
}
(** A seed and advance that give a shiny of the species, and how to reach them.
*)

val total_ms : t -> int
(** The four waits added. *)

val find :
  ?calibrations:Rng_timings.calibrations ->
  ?super_rod:bool ->
  ?fishing:bool ->
  ?safari_route_ms:int ->
  ?exclude_targets:(int * int) list ->
  ?advance_parity:Landing_parity.parity ->
  ?min_delay_ms:int ->
  Rng_timings.frame_model ->
  delays:int array ->
  seeds:int array ->
  Wild_encounter.slot array ->
  species:string ->
  tid_xor_sid:int ->
  min_advance:int ->
  max_advance:int ->
  t option
(** Over [seeds.(i)] at [delays.(i)] and [min_advance..max_advance], timed with
    [calibrations] for fishing ([fishing], default [super_rod]: 5-slot
    thresholds), a Safari Zone route ([safari_route_ms]) or Sweet Scent. Skips
    [exclude_targets], advances off [advance_parity], rows under [min_delay_ms].
*)

val describe : t -> string
(** ["seed BEF4 at 30740 ms, advance 1555: ekans Lv 15, nature 6, PID 26D0850C"].
*)
