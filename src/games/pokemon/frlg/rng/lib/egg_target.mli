(** The Day Care egg an RNG attempt aims at: of the shiny eggs two seed lists
    and advance ranges offer, the one reached soonest.

    The egg math is {!Egg_search}'s, a port of the egg half of the fork's
    [Pokemon/Pokemon_AdvRng.{h,cpp}]. The search itself is new: the fork's
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp] takes its held
    and pickup seeds and advances as options the player finds in a tool, and has
    no search for them. A shiny egg needs only its PID, so the search reads the
    PID's two halves and no IVs: the held half from a held state that makes an
    egg, the other from the pickup state's [s0], whatever its method. *)

type t = {
  held : Rng_state.t;
      (** The held state ([rng_method] [Any]): the step that makes the egg. *)
  pickup : Rng_state.t;
      (** The pickup state ([rng_method] [Any]): the Day Care man's egg. *)
  pid : int;
  shiny : Pokemon_generation.shiny_type;  (** [Star] or [Square]. *)
}
(** A held and a pickup state whose egg is shiny. *)

val find :
  Egg_search.compatibility ->
  tid_xor_sid:int ->
  held:Egg_search.range ->
  pickup:Egg_search.range ->
  t option
(** The shiny egg with the fewest held and pickup advances added together; on a
    tie the fewer held advances, then the held seed, then the pickup seed
    earlier in its list. [None] when the ranges hold none. *)

val describe : t -> string
(** ["held 5A0E advance 134, pickup BEF4 advance 59: PID 7F44B5BC, star"]. *)
