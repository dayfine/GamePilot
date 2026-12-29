(** The dex box layout (docs/roadmap/home-swsh-sv-dex-boxes.md): the species
    each section of destination boxes holds in National Dex order, which games a
    section's copies must enter, and the milestones that fill only part of it. A
    layout placed at a first destination box gives each species its target slot.
*)

type section = {
  name : string;  (** ["swsh_sv_overlap"], ["swsh_only"] or ["sv_only"]. *)
  boxes : int;  (** HOME boxes the section takes. *)
  species : int list;  (** National Dex numbers, in slot order. *)
  games : string list;  (** {!section_games} of [name]. *)
}
(** A run of destination boxes holding one group of species. *)

type odd_box_sync = {
  synced_section : string;  (** ["sv_only"] or ["swsh_only"]. *)
  first : int;  (** The first National Dex number synced from odd boxes. *)
  last : int;  (** The last one. *)
  odd_boxes : int list;
      (** The living dex boxes that hold them: {!odd_box} of each number. *)
}
(** A National Dex range of one section's game that the game syncs straight from
    the living dex's odd boxes, so the section leaves it out. *)

type t = {
  sections : section list;
      (** The three sections, in the order above: their boxes follow on. *)
  sv_milestones : (string * int) list;
      (** SV milestones by name: how many [sv_only] species, from the first,
          they fill besides the overlap section. *)
  odd_box_sync : odd_box_sync list;
      (** The ranges synced from odd boxes; no section lists their species. *)
}
(** The whole layout, before it is placed at a first box. *)

val first_living_box : int
(** 21, the box that holds National Dex 1 to 30: boxes 1 to 20 are the user's
    staging area. *)

val odd_box : int -> int
(** The living dex box that holds a National Dex number's canonical copy: every
    other box from {!first_living_box} holds the next 30. *)

val section_names : string list
(** The sections a layout has, in order. *)

val section_games : string -> (string list, string) result
(** The games a section's copies must all enter: both for the overlap, ["swsh"]
    or ["sv"] for the others; an error for any other name. *)

type target = {
  section : string;
  national : int;
  games : string list;  (** The section's games. *)
  place : Home_box.place;  (** The species' slot. *)
}
(** The slot a species goes in. *)

val fits : target -> Home_box.pokemon -> bool
(** Whether the Pokémon fills the target: the same species, and it can enter
    every game the target needs. *)

type selection = {
  range : int * int;  (** The layout's first and last destination box. *)
  targets : target list;  (** The milestone's targets, in layout order. *)
  boxes : int list;  (** The boxes the milestone's targets sit in. *)
  all_targets : target list;  (** Every target of the layout. *)
  odd_boxes : odd_box_sync list;
      (** The odd box ranges of the milestone's sections. *)
  milestone : string;
}
(** The targets one run works on. *)

val select : t -> start:int -> milestone:string -> (selection, string) result
(** The layout placed from HOME box [start], narrowed to [milestone] (["all"],
    ["galar_400"]: the sections SwSh needs, or one of the layout's SV ones); it
    may cover source boxes, to re-pack an old placement in place. An error when
    the layout does not fit from [start], or the milestone is unknown. *)
