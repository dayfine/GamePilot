(** Gen 3 species types, type lookups, and ability immunities, backed by
    {!Type_chart} and {!Species_battle}. *)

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

val name_of_type : poke_type -> string
(** The lowercase name of a type (["water"]). *)

val eff : poke_type -> poke_type -> float
(** Single-type attacking-vs-defending multiplier ([0.0], [0.5], [1.0], [2.0]),
    from {!Type_chart}. *)

val species_types : string -> poke_type list
(** Species's type(s) by slug (case-insensitive), from {!Species_battle}, or
    [[]] if unknown. *)

val known_species : string -> bool
(** [true] when [slug] (case-insensitive) is in {!Species_battle} (including
    ["nidoran"] for untagged Nidoran text). *)

val species : string list
(** Every Kanto species slug (National Dex 1–151), in Dex order. *)

val ability_immune : poke_type -> string -> bool
(** [true] when the foe's Gen 3 ability grants immunity to [mtype] (Water
    Absorb, Levitate, Volt Absorb, Flash Fire). *)
