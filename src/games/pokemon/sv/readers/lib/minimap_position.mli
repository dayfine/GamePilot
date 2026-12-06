(** Player position on a north-up Paldea reference map, read from the overworld
    minimap ([core.gray_pixels@1]) and the minimap's N angle
    ({!Radar_north.read}) with no menu opens.

    The minimap shows the same artwork as the closest-zoom full map (one [ZR]
    press) at 0.462x scale, rotated by the camera heading. Given a north-up
    reference stitched at that minimap scale (binary PGM [P5]), the reader
    de-rotates the minimap's terrain ring (excluding the central player dot and
    the upper yellow view cone) and runs coarse-to-fine zero-mean normalized
    cross-correlation (NCC) against the reference. *)

type point = { x : float; y : float }
(** A player position on the north-up reference map, in minimap pixels. *)

type match_result = { point : point; score : float }
(** A localized position together with its NCC score in [-1, 1]. *)

type reference
(** A north-up 8-bit grayscale reference map at minimap scale. *)

val id : string
(** Probe id (["sv.minimap_pixels"]). *)

val box : Switch.Native_box.t
(** The 230x230 minimap square in 1920x1080 native pixels, centred on the
    radar's centre (1740, 899). *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Subscribe [core.gray_pixels@1] over {!box}. *)

val poco_path_reference : string
(** Repository-relative path to the Cabo Poco / Poco Path / Lighthouse reference
    PGM. *)

val of_pgm : string -> (reference, string) result
(** [of_pgm bytes] decodes a binary PGM ([P5], maxval 255) reference map. *)

val reference_size : reference -> int * int
(** [(width, height)] of the reference map, in minimap pixels. *)

val reference_pgm : reference -> Gray_pgm.t
(** The reference map's pixels, for {!Map_position}. *)

val min_score : float
(** Minimum NCC score accepted by {!read} (0.28; clean overworld frames score
    0.55 to 0.87, frames with a Tera Raid crystal and flypoint icon inside the
    ring scored 0.30 to 0.38 before icons were left out of weak matches, and
    false peaks stay below 0.25). *)

val read_match :
  ?around:point * float ->
  reference ->
  north_rad:float ->
  Effects.measurements ->
  match_result option
(** [read_match ?around reference ~north_rad m] localizes the minimap in [m] on
    [reference], returning the best match regardless of {!min_score}. A whole
    ring's match under 0.5 is tried again without the icons ({!Minimap_icons}),
    and that match is returned when it wins. When [around] is
    [(centre, radius)], restricts the coarse search to [centre] plus or minus
    [radius] pixels. Returns [None] when the probe is absent, its pixel buffer
    has the wrong size, or the reference is smaller than the minimap ring. *)

val read_masked_match :
  around:point * float ->
  reference ->
  north_rad:float ->
  Effects.measurements ->
  match_result option
(** Like {!read_match} near [around], always leaving the icons
    ({!Minimap_icons.mask}) out of the match. *)

val read :
  ?around:point * float ->
  reference ->
  north_rad:float ->
  Effects.measurements ->
  point option
(** Like {!read_match}, returning [Some m.point] only when
    [m.score >= min_score]. *)
