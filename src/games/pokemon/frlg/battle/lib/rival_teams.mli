(** Rival trainer parties per player starter and story encounter, from
    pokefirered's [src/data/trainer_parties.h].

    The rival picks the type that beats the player's starter: Squirtle ->
    [*_BULBASAUR], Charmander -> [*_SQUIRTLE], Bulbasaur -> [*_CHARMANDER]. *)

(** Player's chosen starter at Oak's lab. *)
type starter =
  | Bulbasaur  (** Player picked Bulbasaur; rival takes Charmander. *)
  | Charmander  (** Player picked Charmander; rival takes Squirtle. *)
  | Squirtle  (** Player picked Squirtle; rival takes Bulbasaur. *)

(** Story rival encounter in FireRed/LeafGreen. *)
type encounter =
  | Oaks_lab  (** First tutorial battle in Professor Oak's lab. *)
  | Route22_early  (** Optional early Route 22 battle before Pewter. *)
  | Cerulean  (** Cerulean City north bridge encounter. *)
  | Ss_anne  (** S.S. Anne 2F corridor encounter. *)
  | Pokemon_tower  (** Pokémon Tower 2F encounter. *)
  | Silph  (** Silph Co. 7F encounter. *)
  | Route22_late  (** Late Route 22 encounter before Victory Road. *)
  | Champion  (** Indigo Plateau Champion battle. *)

val starter_of_string : string -> (starter, string) result
(** Parses ["bulbasaur"], ["charmander"], or ["squirtle"] (case-insensitive). *)

val encounter_of_string : string -> (encounter, string) result
(** Parses an encounter slug: ["oaks_lab"], ["route22_early"], ["cerulean"],
    ["ss_anne"], ["pokemon_tower"], ["silph"], ["route22_late"], or
    ["champion"]. *)

val foes : starter:starter -> encounter:encounter -> string list
(** Species slugs (lowercase, in party order) of the rival's team for [starter]
    at [encounter]. *)

val foes_for :
  starter:string -> encounter:string -> (string list, string) result
(** Convenience wrapper over {!starter_of_string}, {!encounter_of_string}, and
    {!foes}. *)
