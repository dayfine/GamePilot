(** Reader: the Pokémon's icon in a slot of HOME's box ({!Box_view.Home_box}),
    as 8-bit grayscale pixels ([core.gray_pixels@1]) for {!Icon_match}.

    An icon bobs up and down by a few pixels as it idles, so the probe's window
    is taller than the icon by {!bob} rows above and below. The icon is cut
    below the slot's top corners, where HOME draws the no-entry mark
    ({!No_entry_mark}) and other badges over it, and those rows stay out of the
    window at every bob. The cursor's arrow and its name label sit above the
    first row's window, so a slot under the cursor reads as any other. *)

val width : int
(** The icon's width in pixels (72). *)

val height : int
(** The icon's height in pixels (47): from 7 rows above the slot's centre to 40
    below. *)

val bob : int
(** How far the window reaches above and below the icon (10 rows): one copy of a
    species was seen up to 8 rows higher or lower than another. *)

val window_height : int
(** [height + 2 * bob]. *)

val slot_probe : Box_view.slot -> Wire.probe_spec
(** Window probe for one slot of either HOME's box or the game's box. *)

val probes : unit -> Wire.probe_spec list
(** One window probe per slot of HOME's box. *)

val window : Effects.measurements -> Box_view.slot -> string option
(** The slot's window, [width * window_height] gray bytes row by row; [None]
    when the probe did not read. *)

val icon : string -> string
(** A window's middle rows, the icon at rest: [width * height] bytes. *)
