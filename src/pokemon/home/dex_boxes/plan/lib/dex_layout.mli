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

type t = {
  sections : section list;
      (** The three sections, in the order above: their boxes follow on. *)
  sv_milestones : (string * int) list;
      (** SV milestones by name: how many [sv_only] species, from the first,
          they fill besides the overlap section. *)
}
(** The whole layout, before it is placed at a first box. *)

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
  milestone : string;
}
(** The targets one run works on. *)

val select :
  t ->
  source_boxes:int list ->
  start:int ->
  milestone:string ->
  (selection, string) result
(** The layout placed from HOME box [start], narrowed to [milestone]. An error
    when the layout does not fit in HOME from [start], when it would cover one
    of [source_boxes], or for an unknown milestone. The milestones are ["all"]
    (every target), ["galar_400"] (the two sections SwSh needs) and the layout's
    SV ones. *)
