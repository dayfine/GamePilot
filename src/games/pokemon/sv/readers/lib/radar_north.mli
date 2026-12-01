(** Reader: the angle of the green N on the minimap's
    radar, which gives the way the camera faces; ported from PokemonSV_DirectionDetector.cpp's north read. In the radar box (0.815, 0.680, 0.180, 0.310 of the
    frame) the blobs of green (red 0 to 50, green 100 to 230, blue 0 to 80) of
    50 pixels or more; those the fork's direction-icon matcher takes
    (PokemonSV/Map/DirectionIcon-Template.png cut as {!template}: aspect and
    fill within 0.8 to 1.2 of the template's, a score under 60); the first
    whose centre lies 135 to 155 pixels from the radar's centre, (0.9061,
    0.8328) of the frame, is the N. The reading is the N's angle clockwise
    from up, radians in [0, 2 pi), as the fork's direction: 0 when the camera
    faces north, and it grows as the camera turns west
    (SV AutoStory's Camera_turn turns it into a compass heading).

    On console A's frames (Violet outside the house, 2026-11-30, four
    headings) the N scores 15 to 29 and lies 144 to 146 pixels out; every other
    green blob scores 68 or more. With blue plus 12 or brightness times 1.1 the
    fork's range drops the N and nothing reads (no wrong angle).

    Where it differs: the fork finds the radar's centre by its yellow ball and
    falls back on (0.9061, 0.8328) when the ball is off; this always uses the
    fallback. It takes the N's centre of gravity; the daemon's blob gives its
    box, whose middle this takes. *)

val template : string
(** ["src/games/pokemon/sv/assets/templates/direction_north.png"] from the repo
    root: the Packages image's largest green blob, cropped as the fork crops a
    matcher's template (write_find_templates.py's crop). *)

val probes : picture:Wire.box -> template:string -> Wire.probe_spec list
(** The radar's [core.find@1] probe, the template's hash (or, offline, its file
    name) asking for each blob's score. *)

val north_angle_of_blobs : Wire.Blob_find.blob list -> float option
(** The N's angle from the radar's blobs, as {!read} computes it; for tests. *)

val read : Effects.measurements -> float option
(** The N's angle, radians; [None] when no N reads or the probe is missing. *)
