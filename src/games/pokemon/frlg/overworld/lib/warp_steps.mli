(** Which warp a press takes in FireRed, for {!Frlg_steps}: moved out of it, as
    the fork's Overworld/PokemonFRLG_OverworldRoute reads exit mats, doors and
    warps taken on a step, and changed to skip a hole's landing and to find a
    hole (for walks that avoid them), rules of GamePilot's own.

    A hole's landing on the floor below is a warp event of the map file, back up
    to the hole ([walk_into] on PokemonSimulation's Seafoam Islands B1F (21, 8)
    and (29, 8)); every landing is found from the one-way warps that land there.
    pokefirered runs a warp event only on a warp tile
    ([MetatileBehavior_IsWarpDoor] and the like, src/field_control_avatar.c),
    and the landing is plain floor, so the game never takes it: here it is no
    warp. *)

open Grid_maps
open Grid_geometry

type landings
(** Where the maps' holes (one-way warps) land. *)

val landings : Connected_maps.t -> landings
(** Every hole's landing on the maps. *)

val warp_at : landings -> Map_data.t -> Tile_pos.t -> Map_features.warp option
(** The warp on the tile, if there is one, unless the tile is a hole's landing.
*)

val exit_mat :
  landings ->
  Map_data.t ->
  Tile_pos.t ->
  Direction.t ->
  Map_features.warp option
(** The exit mat the player stands on, walked off its way. *)

val door_ahead :
  landings ->
  Map_data.t ->
  Tile_pos.t ->
  Direction.t ->
  Map_features.warp option
(** The door or warp walked into on the tile ahead, going north. *)

val warps_on_step : Map_features.warp -> bool
(** A ladder or cave mouth, taken by stepping onto it. *)

val hole_at : landings -> Map_data.t -> Tile_pos.t -> bool
(** Whether the tile is a hole: a hole tile ([H]), or a one-way warp's (a drop)
    that is no hole's landing. *)

val off_maps :
  landings ->
  Connected_maps.t ->
  Map_data.t ->
  Tile_pos.t ->
  Direction.t ->
  bool
(** Whether pressing the direction from the tile takes a warp (an exit mat, a
    door ahead, or a ladder or hole stepped onto) to a map not loaded. Moved out
    of {!Frlg_steps} unchanged. *)

val walks_out : landings -> Map_data.t -> Tile_pos.t -> bool
(** Whether arriving on the tile, the game walks the player a tile south: a door
    or a cave mouth. *)
