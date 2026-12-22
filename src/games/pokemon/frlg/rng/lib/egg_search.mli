(** Day Care eggs: the step that makes one and its PID's low half ("held"), the
    PID's high half, IVs and inherited stats at pickup, and the search over held
    and pickup seeds for eggs that pass a {!Target_search} filter.

    Port of the egg half of the fork's [Pokemon/Pokemon_AdvRng.{h,cpp}], hits in
    its order. Its searcher's four-argument constructor sets the pickup seed and
    state from the held ones; nothing here copies one into the other. *)

(** How well the two Day Care Pokémon get along: the egg chance in 100 at each
    roll. *)
type compatibility =
  | Low  (** 20: a Ditto and a parent of the same trainer, or the like. *)
  | Medium  (** 50. *)
  | High  (** 70: the same species from two trainers. *)

val compatibility_of_name : string -> (compatibility, string) result
(** ["low"], ["medium"] or ["high"], as options, plans and saved files name it;
    an error for any other name. *)

val compatibility_name : compatibility -> string
(** The inverse of {!compatibility_of_name}. *)

(** Which parent an inherited IV is from. *)
type parent = Parent_a  (** The first. *) | Parent_b  (** The second. *)

type inheritance = {
  hp : parent option;
  attack : parent option;
  defense : parent option;
  spatk : parent option;
  spdef : parent option;
  speed : parent option;
}
(** Per stat, the parent whose IV the egg takes, or [None] for its own. *)

type egg = {
  pid : int;
  gender_value : int;  (** The PID's low byte. *)
  nature : int;  (** The PID mod 25. *)
  ability : int;  (** The PID's lowest bit. *)
  ivs : Pokemon_generation.ivs;  (** The egg's own IVs, before inheritance. *)
  inheritance : inheritance;
}
(** An egg as made at pickup. *)

type parents = {
  parent_a : Pokemon_generation.ivs;
  parent_b : Pokemon_generation.ivs;
}
(** The two Day Care Pokémon's IVs. *)

type range = { seeds : int list; min_advance : int; max_advance : int }
(** Initial seeds, each searched from [min_advance] to [max_advance] inclusive.
*)

type hit = { held : Rng_state.t; pickup : Rng_state.t }
(** A held state ([rng_method] [Any]) and a pickup state (its method) whose egg
    passes the filter. *)

val egg_held : compatibility -> Rng_state.t -> bool
(** Whether the step's compatibility roll, [s0]'s high half, makes an egg. *)

val held_pid_low : Rng_state.t -> int
(** The PID's low half drawn after the roll: [s1]'s high half mod 0xfffe, plus
    1. *)

val egg_of_pickup : Rng_state.t -> held_pid_low:int -> egg
(** The egg made at the pickup state: the PID's high half from [s0], then the
    two IV words and the six inheritance draws, spaced as its [rng_method] says
    ([Method1] to [Method4]: normal, split, alternate, mixed; [Any] as
    [Method1]). *)

val generate : held:Rng_state.t -> pickup:Rng_state.t -> egg
(** {!egg_of_pickup} with {!held_pid_low} of [held], whether or not [held] makes
    an egg. *)

val pokemon_of_egg : egg -> parents -> Pokemon_generation.result
(** The hatched Pokémon: the egg's PID, and each IV its parent's where
    inherited, else the egg's own. *)

val search :
  Target_search.filters ->
  Target_search.trainer ->
  compatibility ->
  parents ->
  held:range ->
  pickup:range ->
  hit list
(** Every held state of [held] that makes an egg, crossed with every pickup
    state of [pickup] and each method the filter allows, whose hatched Pokémon
    passes {!Target_search.matches} (its [species] and [level] unread). *)
