(** Whether a step on foot changes level, which the game forbids: pokefirered's
    [IsElevationMismatchAt] (src/event_object_movement.c) blocks a move between
    two tiles whose elevations differ, unless either is 0 (stairs, any level) or
    15 (a bridge). Ruin Valley's plateau (elevation 5) beside its grass (3) is
    one such edge with no wall between. GamePilot's own: the fork's maps have no
    elevations. *)

val blocks :
  Grid_maps.Map_data.t ->
  from:Grid_geometry.Tile_pos.t ->
  Grid_geometry.Tile_pos.t ->
  bool
(** Whether the map's elevations forbid the step from [from] onto the tile;
    [false] on a map with no elevations, or off its edge (a connection). *)

val step_blocked :
  surfing:bool ->
  Grid_maps.Map_data.t ->
  Grid_geometry.Direction.t ->
  Grid_geometry.Tile_pos.t ->
  Grid_geometry.Tile_pos.t ->
  bool
(** A step that way into the first tile, landing on the second (beyond it over a
    ledge): {!blocks} from the tile the step leaves. Never blocked while
    [surfing] ([Surf_tiles] judges those steps). *)
