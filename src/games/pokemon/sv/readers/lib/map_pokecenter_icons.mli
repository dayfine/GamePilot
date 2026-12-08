(** Reader: Pokémon Center icons on the map app (Y), ported from
    Inference/Map/PokemonSV_MapPokeCenterIconDetector.cpp (used by
    Programs/PokemonSV_WorldNavigation.cpp to snap the cursor to a Center).

    Where it differs: accepts blobs down to {!min_area} (200 px) instead of the
    fork's 350 px so blurred low-resolution frames still reach the template
    matcher. *)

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
(** The fork's readable part of the map, (0.197, 0.182, 0.678, 0.632) of the
    frame. *)

val min_area : float
(** 200 pixels. *)

val probes : picture:Wire.box -> template:string -> Wire.probe_spec list
(** The map's [core.find@1] probe, the template's hash (or, offline, its file
    name) asking for each blob's score. *)

val is_icon : Wire.Blob_find.blob -> bool
(** Whether the fork's matcher takes the blob. *)

val read : Effects.measurements -> icon list
(** The icons' centres, in the probe's order; none when the probe is missing. *)
