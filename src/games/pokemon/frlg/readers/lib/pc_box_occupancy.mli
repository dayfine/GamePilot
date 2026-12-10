(** Reader: which of a box's 30 slots hold a Pokémon, from one frame of the PC's
    box screen. GamePilot's own: the fork tells one slot at a time, the one
    under the hand, by PKMN DATA
    (Inference/Box/PokemonFRLG_BoxCellOccupiedDetector.cpp,
    {!Pc_box_screen.panel_occupied}).

    A slot holds a Pokémon when the core of its icon has dark pixels: every
    species' icon and the egg's has a dark outline, and none of the 16
    wallpapers has a pixel that dark inside the box. The grey question mark an
    invalid species shows (mGBA's ACE box) has none and reads empty.

    The hand points at a slot from above, so its outline can darken the slot
    above the one it points at, and over an empty slot its shadow darkens that
    slot. Read with the hand on the box title, where neither falls on a slot, or
    on the first slot, where only that slot is in doubt. *)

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
(** The 30 slots in row-major order, each holding a Pokémon when its
    {!dark_share} is at least {!min_dark_share}; [None] when any probe is
    missing. *)
