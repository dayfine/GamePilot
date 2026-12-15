(** Reader: the player's position on a north-up reference map, read from the map
    app (Y) in its fixed view at closest zoom (one ZR), where the cursor opens
    on the player (docs/design/sv/SV-Walk-Compass-And-Map-Check.md).

    Not in the fork: Programs/AutoStory/PokemonSV_AutoStoryTools.cpp only checks
    whether the cursor sits on a Pokémon Center. *)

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
