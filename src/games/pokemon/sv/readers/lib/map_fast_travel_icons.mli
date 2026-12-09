(** Reader: the fast-travel icons on the map app (Y), each a blue disc with a
    white wing, the flypoints that are no Pokémon Center (a watchtower, say);
    ported from the fork's Inference/Map/PokemonSV_FastTravelDetector.cpp, which
    the fork's fly to a fast-travel point
    (Programs/PokemonSV_WorldNavigation.cpp, [FlyPoint::FAST_TRAVEL]) uses to
    put the cursor on the nearest one.

    In the fork's readable part of the map ({!box}, the same as
    {!Map_pokecenter_icons.box}), the blobs of white (each channel 180 to 255)
    of {!min_area} pixels or more that the fork's matcher takes:
    PokemonSV/Map/FastTravelIcon-Template.png cut as {!template}, aspect within
    0.8 to 1.2 and fill within 0.9 to 1.4 of the template's, a score under 95.

    Where it differs: the fork keeps the score under 80 and the blob at 150
    pixels or more so the wing badge of a registered Pokémon Center is not read
    as one. On the 1080p map frames in images/fast-travel-icons the icon's wing
    scores 58 to 60 and holds 162 to 168 pixels, but a frame 10 % darker leaves
    it 125 pixels and a score of 79, while a Center's badge scores 93 to 105
    with 111 to 147 pixels So this takes 100 pixels and a score under 95, and
    {!away_from_centres} drops the badges by where they sit instead. *)

type icon = Map_pokecenter_icons.icon = { x : float; y : float }
(** An icon's centre, pixels of the 1920x1080 frame: the same as a Center's. *)

val template : string
(** ["src/games/pokemon/sv/assets/templates/fast_travel_icon.png"] from the repo
    root: the Packages image's largest white blob (each channel 200 to 255, as
    the fork's matcher cuts its template), cropped as
    src/games/pokemon/plza/assets/extract/write_find_templates.py crops one. *)

val id : string
(** Probe id (["sv.map_fast_travel_icons"]). *)

val box : Switch.Native_box.t
(** The fork's readable part of the map, (0.197, 0.182, 0.678, 0.632) of the
    frame. *)

val min_area : float
(** 100 pixels (the fork's least object is 150 at 1080p). *)

val probes : picture:Wire.box -> template:string -> Wire.probe_spec list
(** The map's [core.find@1] probe, the template's hash (or, offline, its file
    name) asking for each blob's score. *)

val is_icon : Wire.Blob_find.blob -> bool
(** Whether the fork's matcher takes the blob. *)

val read : Effects.measurements -> icon list
(** The icons' centres, in the probe's order; none when the probe is missing. *)

val badge_px : float
(** 40 px of the 1080p frame: a registered Pokémon Center's wing badge is about
    20 px from its icon's centre. *)

val away_from_centres :
  centres:Map_pokecenter_icons.icon list -> icon list -> icon list
(** The icons farther than {!badge_px} from every Center icon read
    ({!Map_pokecenter_icons.read}): a badge that passes the matcher is dropped.
*)

val read_away_from_centres : Effects.measurements -> icon list
(** {!read} less the icons by a Center's ({!away_from_centres}): needs this
    probe and {!Map_pokecenter_icons}'. *)
