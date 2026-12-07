(** Reader: the white triangle on Clavell's portrait at the top right during the
    Levincia gym's hide-and-seek, ported from
    PokemonSV_WhiteTriangleDetector.cpp (its WhiteTriangleWatcher, the box of
    PokemonSV_AutoStory_Segment_22.cpp's checkpoint 52): blobs of the fork's
    grey bands matched to the fork's triangle template.

    Where it differs: one more colour range, 200 to 255, since our capture's
    triangle is too small in the fork's bands (the .ml gives the numbers). *)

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
