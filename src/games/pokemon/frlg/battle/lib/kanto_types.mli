(** Gen 3 Kanto type chart, species types, and ability immunities (fork's
    AutoStory/BattleData/type_chart.json and species.json). *)

(** Elemental types in Generation III. *)
type poke_type =
  | Normal  (** Normal type. *)
  | Fire  (** Fire type. *)
  | Water  (** Water type. *)
  | Electric  (** Electric type. *)
  | Grass  (** Grass type. *)
  | Ice  (** Ice type. *)
  | Fighting  (** Fighting type. *)
  | Poison  (** Poison type. *)
  | Ground  (** Ground type. *)
  | Flying  (** Flying type. *)
  | Psychic  (** Psychic type. *)
  | Bug  (** Bug type. *)
  | Rock  (** Rock type. *)
  | Ghost  (** Ghost type. *)
  | Dragon  (** Dragon type. *)
  | Dark  (** Dark type. *)
  | Steel  (** Steel type. *)

val type_of_name : string -> poke_type option
(** The type of a lowercase name (["water"]); [None] for any other text. *)

val eff : poke_type -> poke_type -> float
(** Single-type attacking-vs-defending multiplier ([0.0], [0.5], [1.0], [2.0]).
*)

val species_types : string -> poke_type list
(** Species's type(s) by lowercase slug, or [[]] if unknown. *)

val known_species : string -> bool
(** [true] when [slug] is in the Kanto species table. *)

val species : string list
(** Every slug in the Kanto species table. *)

val ability_immune : poke_type -> string -> bool
(** [true] when the foe's Gen 3 ability grants immunity to [mtype] (Water
    Absorb, Levitate, Volt Absorb, Flash Fire). *)
