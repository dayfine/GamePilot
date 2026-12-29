(** Checking that a row of a Pokémon HOME box holds a team ({!Team_check}), from
    the Switch's HOME menu to it again: open Pokémon HOME on the game
    ({!Home_launch}), harvest icon templates ({!Icon_templates}) from the living
    dex's boxes, page to the team's box, read its slots' species
    ({!Icon_match}), and close HOME. Nothing is moved and HOME is never saved.
    GamePilot's own. *)

type config = {
  box : int;  (** the HOME box the team sits in (1 to 300) *)
  slots : int list;  (** its slots to read, 1 to 30 row by row *)
  template_boxes : int list;
      (** the living dex's boxes to harvest templates from, in paging order *)
}
(** Where the team is and where its templates come from. *)

val row_slots : int -> int list
(** The six slots of a row (1 to 5): row 1 is slots 1 to 6. *)

val living_dex_boxes : int list
(** Every odd box from 21 to 89: the living dex, National Dex 1 to 1025. *)

val living_dex_place : int -> int * int
(** The living dex's box and slot for a National Dex number:
    [Icon_templates.living_dex_species] backwards. *)

type game_steps = {
  open_box : int -> (Effects.measurements, string) result;
      (** Page HOME's box to the number and read a settled frame of it. *)
  log : string -> unit;  (** Log a status line. *)
}
(** What {!check} reads in the game. *)

val check :
  game_steps -> config -> Team_check.team -> (Team_check.verdict, string) result
(** Harvest [template_boxes], then read [box]'s [slots]. An error when a box
    does not open, or a member has no template (its living-dex slot did not read
    filled, or its box is not harvested): its slot could not read as it. *)

val run :
  log:(string -> unit) ->
  picture:Wire.box ->
  Home_bank.templates ->
  config ->
  Team_check.team ->
  (Team_check.verdict, string) result
(** {!check} on the console: needs the native frame and all ten box-number
    digits' templates ({!Box_view.complete}). HOME is closed after the check,
    whatever it found. *)
