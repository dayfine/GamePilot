(** Reader: SV's in-game box screen (main menu X, then Boxes), 1080p, any
    language: the party column at the left (six cards), the box's grid of six
    columns by five rows, the box's number in the header, where the yellow
    cursor is, which slots hold a Pokémon, whether the cursor carries one, and
    whether a Pokémon's action menu (Move ... Release) is open.

    Not a port: the fork reads this screen with [BoxDetector] and
    [BoxEmptySlotDetector]
    (PokemonSV/Inference/Boxes/PokemonSV_BoxDetection.cpp), which find the
    cursor's gradient arrow. This reader reads the yellow highlight's corners
    instead, and the dark bars and hints around the grid; the slot boxes and the
    empty-slot test (spread under 20) are the fork's. No text is read but the
    box's digits, so Violet in English and Scarlet in Traditional Chinese read
    the same. *)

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
    the header's digits ([core.gray_pixels@1]), each place's four corners and
    each slot's body. *)

val shown : Effects.measurements -> bool
(** The box screen is up: the tab bar's strip at the top left and the bottom
    bar's left end both dark and flat, tinted as the screen's background. The
    main menu, the overworld, Pokémon HOME and the Switch's dialogs read
    [false]. *)

val cursor : Effects.measurements -> place option
(** The one place whose highlight is yellow: two of its four corners or more
    flat yellow (a wide Pokémon or a carried one hides the others). [None] when
    the screen is not {!shown}, or no place or more than one reads so (the
    cursor on the header or a button). *)

val occupied : Effects.measurements -> place -> bool option
(** Whether the place's slot holds a Pokémon: its body's channels spread 20 or
    more (the fork's empty-slot test). Only meaningful where nothing lies over
    the slot: not the cursor's place (its yellow and arrow), not under the
    action menu or a name's tooltip (above the cursor's cell). [None] when the
    body is not probed. *)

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
