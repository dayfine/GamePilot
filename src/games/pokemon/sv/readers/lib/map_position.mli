(** Reader: the player's position on a north-up reference map, read from the map
    app (Y) in its fixed view at its closest zoom (one ZR), where the map opens
    with its cursor on the player
    (docs/design/SV-Walk-Compass-And-Map-Check.md).

    At that zoom the map is the reference map's artwork at 1/{!scale} of its
    size (dev/maps/README.md). The reader takes [core.gray_pixels@1] over
    {!box}, a part of the map's window clear of the zoom pill, the app's left
    column, the area's name and the view's toast; shrinks it by {!scale} (each
    pixel the mean of the native pixels it covers, as OpenCV's [INTER_AREA]);
    leaves out the cursor (x 800 to 1120, y 400 to 640, as the map stitch masks
    it); and finds it on the reference by zero-mean normalized
    cross-correlation, coarse then fine, near a hint. The player is the cursor's
    centre, (959, 539) of the frame.

    On the map-capture tiles, a tile's own map (the Asado Desert) scores 0.94
    and another capture's map of the same place (West Province, Area One) 0.98;
    another place's map 0.21.

    Not in the fork, which never reads the player's place on the map: its
    nearest is the check that the cursor sits on a Pokémon Center
    (Programs/AutoStory/PokemonSV_AutoStoryTools.cpp's
    [confirm_cursor_centered_on_pokecenter], whose box is centred on the same
    spot). The correlation is {!Minimap_position}'s, written again over a
    rectangle instead of a de-rotated ring. *)

val id : string
(** Probe id (["sv.map_window_pixels"]). *)

val box : Switch.Native_box.t
(** x 400 to 1630, y 310 to 790 of the 1920x1080 frame. *)

val scale : float
(** 0.462: one reference pixel per 1/0.462 native pixels of the map. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** [core.gray_pixels@1] over {!box}, the latest frame's. *)

val min_score : float
(** 0.7, the least score {!read} takes. *)

val shrink : Gray_pgm.t -> Gray_pgm.t
(** The native window shrunk by {!scale} (sides rounded), each pixel the
    area-weighted mean of the native pixels under it. *)

val locate :
  around:Minimap_position.point * float ->
  Minimap_position.reference ->
  Gray_pgm.t ->
  Minimap_position.match_result option
(** [locate ~around:(hint, radius) reference window]: the best match of the
    shrunk [window] whose player lies within [radius] (a square) of [hint],
    regardless of {!min_score}; a match needs half the window's samples on the
    reference. [None] when no place qualifies or the window is flat. *)

val read_match :
  around:Minimap_position.point * float ->
  Minimap_position.reference ->
  Effects.measurements ->
  Minimap_position.match_result option
(** {!locate} on the probe's window after {!shrink}; [None] when the probe is
    missing or its size is not {!box}'s. *)

val read :
  around:Minimap_position.point * float ->
  Minimap_position.reference ->
  Effects.measurements ->
  Minimap_position.point option
(** {!read_match}'s point when it scores {!min_score} or more. *)
