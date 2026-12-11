(** Reader: the destination marker (an orange hexagon with a white flag) on the
    minimap, at the destination or on the rim in its direction. Ported from
    Inference/Map/PokemonSV_DestinationMarkerDetector.cpp as
    Programs/AutoStory/PokemonSV_AutoStoryTools.cpp's [confirm_marker_present]
    uses it (the orange matcher, and the yellow one for a marker under the
    radar's beam). Where it differs (the box, the scores, a yellow blob's least
    side; the fork's arrival box not read): the .ml's top comment. *)

type marker = { x : float; y : float }
(** A marker's centre, pixels of the 1920x1080 frame. *)

val template : string
(** ["src/games/pokemon/sv/assets/templates/destination_marker.png"] from the
    repo root: DestinationMarkerIcon-Template.png's largest orange blob, cropped
    as plza/assets/extract/write_find_templates.py's [crop] does. *)

val yellow_template : string
(** ["src/games/pokemon/sv/assets/templates/destination_marker_yellow.png"]:
    DestinationMarkerIcon-Yellow.png's largest blob of red 180 to 255, green 80
    to 200, blue 0 to 70, cropped the same way. *)

val id : string
(** The orange probe's id (["sv.minimap_destination_marker"]). *)

val yellow_id : string
(** The yellow probe's id (["sv.minimap_destination_marker_yellow"]). *)

val box : Switch.Native_box.t
(** The minimap with the marker sticking past its rim, (0.815, 0.645, 0.180,
    0.355) of the frame. *)

val min_area : float
(** The fork's 150 pixels. *)

val yellow_min_side : float
(** 40 pixels. *)

val max_score : float
(** 82: an orange blob scoring this or more is not a marker. *)

val max_yellow_score : float
(** 51: a yellow blob scoring this or more is not a marker. *)

val probes :
  picture:Wire.box ->
  template:string ->
  yellow_template:string ->
  Wire.probe_spec list
(** The two [core.find@1] probes over {!box}: the orange filter (180, 80, 0) to
    (255, 130, 70) with [template], and the yellow filter (180, 100, 0) to (255,
    190, 70) with [yellow_template], each the template's hash (or, offline, its
    file name) asking for each blob's score. *)

val is_marker : Wire.Blob_find.blob -> bool
(** Whether the orange matcher takes the blob: the template's aspect and fill
    within 0.8 to 1.2, a score under {!max_score}. *)

val is_yellow_marker : Wire.Blob_find.blob -> bool
(** Whether the yellow matcher takes the blob, a score under
    {!max_yellow_score}. *)

val same_marker_px : float
(** Two reads this close (30 px) are one marker. *)

val read : Effects.measurements -> marker list
(** The markers' centres: the orange probe's, then the yellow probe's not within
    {!same_marker_px} of one of them; none when the probes are missing. *)

val present : Effects.measurements -> bool
(** Whether {!read} finds a marker, the fork's [detect] with [check_yellow]. *)
