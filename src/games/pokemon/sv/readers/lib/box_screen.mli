(** Reader: SV's in-game box screen (main menu X, then Boxes), 1080p, any
    language: whether it is up, where the yellow cursor is, which slots hold a
    Pokémon, whether the cursor carries one, whether a Pokémon's action menu
    (Move ... Release) is open, and the header's box number. Not a port: the
    fork's [BoxDetector] (PokemonSV/Inference/Boxes/PokemonSV_BoxDetection.cpp)
    finds the cursor's arrow; this reads the highlight's corners. Only digits
    are read as text. *)

(** A place the cursor can rest on, or a slot that can hold a Pokémon. *)
type place =
  | Party of int  (** a party card, 0 (the lead) to 5 *)
  | Cell of { row : int; col : int }  (** a box slot, both 0-based *)

val place_to_string : place -> string
(** ["party 2"], ["cell 0,3"]: for logs and test output. *)

val party_slots : int
(** The party column's cards: 6. *)

val rows : int
(** The grid's rows: 5. *)

val columns : int
(** The grid's columns: 6. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Every box this reader reads: the bars, the hints, the action menu's dialog,
    the header's digits ([core.gray_pixels@1]), each place's four corners, each
    slot's two sides and each slot's body. *)

val shown : Effects.measurements -> bool
(** The box screen is up: the tab bar at the top left and the bottom bar both
    dark and flat. The main menu, the overworld, Pokémon HOME and the Switch's
    dialogs read [false]. *)

val cursor : Effects.measurements -> place option
(** The one place whose highlight is yellow: two of its four corners, or of a
    slot's corners and two sides, flat yellow (a wide Pokémon or a carried one
    hides the others). [None] when the screen is not {!shown}, or no place or
    more than one reads so (the cursor on the header or a button). *)

val occupied : Effects.measurements -> place -> bool option
(** Whether the place's slot holds a Pokémon (the fork's empty-slot test), when
    nothing lies over it: not the cursor's place, the action menu, nor a name's
    tooltip over the row above the cursor. [None] when not probed. *)

val holding : Effects.measurements -> bool
(** The cursor carries a Pokémon (picked up with Y): the box screen is {!shown}
    and the bottom bar's hints (Y Swap, Draw Selection Box) are gone, the strip
    where they stand as dark and flat as the bar. *)

val action_menu_open : Effects.measurements -> bool
(** A Pokémon's action menu is open (A on a Pokémon not carried): the box screen
    is {!shown} and the menu's dialog box ("What do you want to do with ...?")
    lies dark and flat between the grid's two buttons. A program that moves
    Pokémon with Y never opens it; reading it lets one back out with B. *)

val box_number : Effects.measurements -> int option
(** The header's box number, 1 to 32 in SV, from the trailing digits of "Box N"
    or "盒子 N" ({!Digit_shapes.blobs_right_to_left}). [None] when the screen is
    not {!shown} or the digits do not read: read it with the cursor in the party
    column, where no name's tooltip covers the header. *)
