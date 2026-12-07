(** Reader: the white triangle at the top right of the screen during the
    Levincia gym's hide-and-seek (Clavell's challenge), ported from
    PokemonSV_WhiteTriangleDetector.cpp and its WhiteTriangleWatcher, with the
    box PokemonSV_AutoStory_Segment_22.cpp's checkpoint 52 gives it (0.946,
    0.029, 0.013874, 0.024668 of the frame). In that box, the blobs of each of
    the fork's four grey bands (every channel 240 to 255, 220 to 240, 200 to
    220, 190 to 210) of 100 pixels or more; it shows when one is the fork's
    triangle matcher's shape (PokemonSV/WhiteTriangleIcon-Template.png cut as
    {!template}: aspect within 0.8 to 1.2 and fill within 0.8 to 1.4 of the
    template's, a score under 50).

    Its thresholds are the fork's, not yet measured on our capture: no frame of
    the hide-and-seek has been read here. *)

val template : string
(** ["src/games/pokemon/sv/assets/templates/white_triangle.png"] from the repo
    root: the Packages image's largest blob of every channel 200 to 255 (least
    area 50), cropped as the fork crops a matcher's template
    (write_find_templates.py's crop): 15 x 16 pixels, fill 0.583333. *)

val probes : picture:Wire.box -> template:string -> Wire.probe_spec list
(** The box's [core.find@1] probe, the template's hash (or, offline, its file
    name) asking for each blob's score. *)

val shown : Effects.measurements -> bool
(** A blob in the box is the triangle; [false] when the probe is missing. *)

val watcher : unit -> Effects.measurements -> bool
(** A new WhiteTriangleWatcher: [true] once {!shown} has held on every frame for
    the fork's 250 ms. It keeps state; make one per wait. *)
