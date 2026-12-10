(** Reader: where the main menu's cursor is once the story has opened all of it
    (1080p, any language), as the fork's [MainMenuDetector::detect_location]
    (PokemonSV/Inference/PokemonSV_MainMenuDetector.cpp) reads it: on a party
    card at the left, or on one of the six rows at the right, Bag first (Bag,
    Boxes, Picnic, Poké Portal, Options, Save). The menu keeps the place it was
    left on, so a run reads the cursor before it presses. *)

(** The menu's cursor. *)
type t =
  | Party of int  (** on a party card, 0 (the lead) to 5 *)
  | Row of int  (** on a row, 0 (Bag) to 5 (Save) *)

val bag_row : int
(** The Bag's row: 0. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The seven strips' colours and {!Main_menu.party_probes}. *)

val read : Effects.measurements -> t option
(** The one lit strip's place, or with none lit {!Main_menu.party_cursor}'s
    card; [None] when none reads or more than one strip is lit: the menu is
    closed. *)
