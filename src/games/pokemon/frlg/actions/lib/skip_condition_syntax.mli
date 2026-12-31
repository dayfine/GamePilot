(** Pure syntax parsing and validation for FireRed [skip_if] conditions
    ({!Skip_conditions}): splits [:]\-delimited condition strings, parses
    arguments, and checks species and Fly-map references without reading the
    game. *)

val pokedex_seen : string
(** ["pokedex_seen"]: prefix for a seen-or-caught Kanto Pokédex condition. *)

val pokedex_not_seen : string
(** ["pokedex_not_seen"]: prefix for an unseen Kanto Pokédex condition. *)

val pokedex_caught : string
(** ["pokedex_caught"]: prefix for a caught Kanto Pokédex condition. *)

val party_slot_holds_mail : string
(** ["party_slot_holds_mail"]: prefix for a party-slot Mail check. *)

val party_has_species : string
(** ["party_has_species"]: prefix for a party species presence check. *)

val bag_has_item : string
(** ["bag_has_item"]: prefix for a bag or Berry Pouch item count check. *)

val coins_at_least : string
(** ["coins_at_least"]: prefix for a Coin Case minimum count check. *)

val on_map : string
(** ["on_map"]: prefix for a reckoned current-map check. *)

val route12_snorlax_gone : string
(** ["route12_snorlax_gone"]: exact name for the Route 12 bridge check. *)

val option_holds : Run_options.t -> string -> bool option
(** Evaluates [option:<key>=<val>] or [option:<key>!=<val>] against the run's
    options; [None] for any other condition string. *)

(** The entry a Pokédex condition holds for. *)
type pokedex_want =
  | Seen  (** [pokedex_seen]: seen or caught. *)
  | Not_seen  (** [pokedex_not_seen]: not seen. *)
  | Caught  (** [pokedex_caught]: caught (Poké Ball on its row). *)

type pokedex = {
  species : string list;  (** The condition's species slugs, one or more. *)
  want : pokedex_want;  (** Pokédex entry state required. *)
}
(** A parsed Pokédex condition. *)

(** A parsed [skip_if] condition that {!Skip_conditions} can evaluate. *)
type t =
  | Pokedex of pokedex  (** Pokédex seen, not-seen, or caught check. *)
  | Party_mail of int  (** Party slot (1..6) holds Mail. *)
  | Party_species of string
      (** Party contains a member of this species slug. *)
  | Bag_item of {
      slug : string;  (** Item slug in the bag or Berry Pouch. *)
      min_qty : int;  (** Minimum required quantity (>= 1). *)
    }  (** Bag or Berry Pouch holds at least [min_qty] of [slug]. *)
  | Coins of int  (** Coin Case holds at least this many coins (>= 1). *)
  | Route12_snorlax_gone  (** Route 12 bridge is visibly clear. *)
  | Other  (** Any other condition name or plan flag (not evaluated here). *)

val parse : string -> (t, string) result
(** Parses a [skip_if] condition string, returning a descriptive error for known
    prefixes with invalid arguments and [Ok Other] for unknown condition names.
*)

val on_map_arg : string -> string option
(** The map an [on_map:<map>] condition names; [None] for any other. *)

val check_on_map :
  fly_maps:(unit -> (string list, string) result) ->
  string list ->
  (unit, string) result
(** Checks that each [on_map:<map>] condition among these names a Fly
    destination's map ([fly_maps], loaded only when there is one). *)

val reads_pokedex : string -> bool
(** Whether the condition is a [pokedex_seen], [pokedex_not_seen] or
    [pokedex_caught] condition. *)

val reads_species : string -> bool
(** Whether the condition names a species (a Pokédex one or
    [party_has_species]). *)

val check_syntax : string -> (unit, string) result
(** Checks condition syntax via {!parse}; any unknown condition name passes. *)

val check : Frlg_text.Species_names.t -> string -> (unit, string) result
(** Checks {!parse}, that any Pokédex condition names a Kanto species by its
    slug, and that any [party_has_species] condition names a FireRed species by
    its slug; any other name passes. *)
