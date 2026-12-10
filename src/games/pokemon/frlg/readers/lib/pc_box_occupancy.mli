(** Reader: which of a box's 30 slots hold a Pokémon, from one frame of the PC's
    box screen, by the dark outline every species' icon and the egg's has and no
    wallpaper has inside the box. GamePilot's own: the fork tells only the slot
    under the hand, by PKMN DATA
    (Inference/Box/PokemonFRLG_BoxCellOccupiedDetector.cpp). The grey question
    mark of an invalid species has no outline and reads empty. *)

val slots : int
(** 30: six columns, five rows (pokefirered [IN_BOX_COUNT]). *)

val slot_box : int -> Wire.box
(** The box of row-major slot [p] (0..29): x [90 + 24 col] to 18 wide, y
    [44 + 24 row] to 12 tall, in game pixels: the icon's core, below the box
    frame's top edge on the first row and above its bottom edge on the last. *)

val dark : Color_count.range
(** Every channel 0..100: icon outlines. The darkest wallpaper pixels inside the
    box keep a channel of 115 (Cave's brown, Seafloor's purple), 104 at
    brightness x0.9. *)

val min_dark_share : float
(** 0.004 of a slot's box in {!dark}: an icon fills 0.02 or more on the Switch
    (0.007 shifted), an empty slot 0. *)

val probes : Wire.probe_spec list
(** One [core.color_count@1] probe a slot. *)

val dark_share : Effects.measurements -> int -> float option
(** Slot [p]'s share of {!dark} pixels; [None] when its probe is missing. *)

val occupied : Effects.measurements -> bool list option
(** The 30 slots, row-major: at least {!min_dark_share} dark; [None] when a
    probe is missing. The hand's outline darkens the slot above the one it
    points at, its shadow an empty one it points at: read with the hand on the
    box title, or on the first slot (that one in doubt). *)
