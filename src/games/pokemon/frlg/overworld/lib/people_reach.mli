(** Where the people shown on a map may get in a walk's way: the boxes they
    wander in, and the lines standing trainers look along. Split from
    {!Frlg_steps}, which weighs a step by them. Pure. *)

open Grid_maps

val wander_at :
  hidden:(Map_features.map_object -> bool) ->
  Map_data.t ->
  Grid_geometry.Tile_pos.t ->
  bool
(** Whether someone not [hidden] may wander onto the tile (it is in their wander
    box). *)

val in_trainer_line :
  hidden:(Map_features.map_object -> bool) ->
  Map_data.t ->
  Grid_geometry.Tile_pos.t ->
  bool
(** Whether a trainer not [hidden] who stands still and looks one way sees the
    tile: one of the [sight] tiles ahead of them, up to a wall. *)
