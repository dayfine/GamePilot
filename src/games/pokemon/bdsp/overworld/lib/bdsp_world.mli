(** The BDSP maps AutoStory walks, read from PokemonSimulation
    ([data/games/bdsp/maps/runtime]) and joined where they meet. The runtime
    files say nowhere where a map lies, so the outdoor maps the story crosses on
    foot are placed here on the game's world grid, at the decomp's cells, as the
    fork's AutoStory/Data/PokemonBDSP_AutoStoryStoryMaps.cpp places Route 201,
    Sandgem and Route 202 ([story_maps]). Where we differ: Twinleaf and the
    Verity Lakefront are placed too (the fork plans them one map at a time), at
    the cells their coord events' world tiles give. *)

val maps_dir : string
(** [third_party/PokemonSimulation/data/games/bdsp/maps], from the repo root. *)

val world_name : string
(** ["sinnoh"]: the world grid the placed maps share. *)

val placements : (string * Grid_geometry.Tile_pos.t) list
(** Each placed map and the world tile of its tile (0, 0). *)

val placed : Grid_maps.Map_data.t -> Grid_maps.Map_data.t
(** The map with its world cell, if {!placements} has one. *)

val of_maps : Grid_maps.Map_data.t list -> Grid_maps.Connected_maps.t
(** The maps placed and joined where they meet on the world grid. *)

val load : unit -> (Grid_maps.Connected_maps.t, string) result
(** Every runtime map of {!maps_dir}, placed and joined ({!of_maps}); an error
    names a map file that does not read. *)
