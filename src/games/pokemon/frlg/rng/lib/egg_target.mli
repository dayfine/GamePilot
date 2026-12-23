(** The Day Care egg an RNG attempt aims at, over two seed lists and advance
    ranges: the soonest shiny one ({!find}), or one between shiny ones
    ({!Egg_shiny_pair}).

    The egg math is {!Egg_search}'s, a port. The search is new: the fork's
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp] takes its
    seeds and advances as options. A shiny egg needs only its PID: one half from
    the held state, the other from the pickup state's [s0]. *)

type t = {
  held : Rng_state.t;
      (** The held state ([rng_method] [Any]): the step that makes the egg. *)
  pickup : Rng_state.t;
      (** The pickup state ([rng_method] [Any]): the Day Care man's egg. *)
  pid : int;  (** The aim's own egg's. *)
  shiny : Pokemon_generation.shiny_type;
      (** The aim's own egg's: [Normal] for an aim between shiny advances. *)
  shiny_advances : int list;
      (** The advances of the pickup seed near the aim whose egg is shiny,
          rising: the aim alone for {!find}'s target. *)
}
(** A held state and the pickup state aimed at. *)

(** How a run picks its target. *)
type aim =
  | Single  (** The soonest shiny egg: {!find}. *)
  | Pair  (** The likeliest: {!Egg_shiny_pair.find}. *)

val aim_name : aim -> string
(** ["single"] or ["pair"]: the run option's and the commit file's word. *)

val aim_of_name : string -> (aim, string) result
(** {!aim_name}'s inverse. *)

val fold_states :
  Egg_search.range -> ('a -> seed_index:int -> Rng_state.t -> 'a) -> 'a -> 'a
(** Over every state of the range, seed by seed in list order ([seed_index] its
    place), advances rising. *)

val shiny_highs : tid_xor_sid:int -> int -> int list
(** The eight PID high halves that make a shiny with this low half. *)

val high_half : int -> int
(** The top 16 bits of an RNG word: a pickup state's [s0] gives the PID's high
    half. *)

val make :
  tid_xor_sid:int -> shiny_advances:int list -> Rng_state.t -> Rng_state.t -> t
(** The target with that held and pickup state, its PID worked out. *)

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
(** ["held 5A0E advance 134, pickup BEF4 advance 59: PID 7F44B5BC, star"], and
    ["; shiny at pickup advance 58, 61"] when those are not the aim alone. *)
