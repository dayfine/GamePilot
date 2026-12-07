(** Reader: the Pokémon Center icons on the map app (Y), each a red square with
    a white Poké Ball and, once the Center is a flypoint, a blue feather badge
    at its corner; ported from the fork's MapPokeCenterIconDetector
    (Inference/Map/PokemonSV_MapPokeCenterIconDetector.cpp), which its
    detect_closest_flypoint_and_move_map_cursor_there
    (Programs/PokemonSV_WorldNavigation.cpp) uses to put the cursor on the
    nearest Center.

    In the fork's readable part of the map ({!box}), the blobs of red (red 100
    to 255, green and blue 0 to 100) of {!min_area} pixels or more that the
    fork's icon matcher takes: PokemonSV/Map/PokeCenterIcon-Template.png cut as
    {!template}, aspect within 0.9 to 1.1 and fill within 0.6 to 1.2 of the
    template's, a score under 100. The cursor's red ring is too thin for the
    fill; a Tera Raid's red star scores 125 or more.

    On 1080p frames of the map (two after a long fly, A's menu open) the icons
    score 32 to 62, and 34 to 68 with their colours shifted
    (dev/reader_fixtures/shift_frame.py's nine shifts); every one reads. On
    640-wide run frames, blurred, they score 70 to 81, a few 116; shifted, some
    are lost but nothing else reads. The cursor's pieces and the Tera Raid star
    score 105 or more or fail the aspect or fill.

    Where it differs: the fork's least blob is 350 pixels; this takes 200, so a
    640-wide run frame's blurred icon reaches the matcher (the matcher, not the
    area, tells icons apart). *)

type icon = { x : float; y : float }
(** An icon's centre, pixels of the 1920x1080 frame. *)

val template : string
(** ["src/games/pokemon/sv/assets/templates/pokecenter_icon.png"] from the repo
    root: the Packages image's largest red blob (red 150 to 255, green and blue
    0 to 100), cropped as the fork crops a matcher's template
    (src/games/pokemon/plza/assets/extract/write_find_templates.py's crop). *)

val id : string
(** Probe id (["sv.map_pokecenter_icons"]). *)

val box : Switch.Native_box.t
(** The fork's MAP_READABLE_AREA, (0.197, 0.182, 0.678, 0.632) of the frame. *)

val min_area : float
(** 200 pixels. *)

val probes : picture:Wire.box -> template:string -> Wire.probe_spec list
(** The map's [core.find@1] probe, the template's hash (or, offline, its file
    name) asking for each blob's score. *)

val is_icon : Wire.Blob_find.blob -> bool
(** Whether the fork's matcher takes the blob. *)

val read : Effects.measurements -> icon list
(** The icons' centres, in the probe's order; none when the probe is missing. *)
