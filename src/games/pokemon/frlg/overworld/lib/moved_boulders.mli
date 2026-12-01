(** Where the Strength boulders a run pushed stand, for the walks planned after
    a push: a boulder at its new tile, or gone once it fell through a hole. As
    the fork keeps them (Programs/AutoStory/PokemonFRLG_AutoStoryMovedBoulders),
    where they are run flags ["boulder_at:<map>@<x>,<y>=<x>,<y>"]; here a list
    in the reckoned world ({!Frlg_steps.world}).

    pokefirered: a boulder that ends a push on a hole ([MB_FALL_WARP]) is
    removed for good and the boulder it reveals on the floor below is shown
    ([HandleBoulderFallThroughHole], src/field_control_avatar.c).

    Where we differ: the fork forgets every boulder off a floor switch once the
    player leaves the map; a boulder that fell through a hole stays gone here
    too, as its hide flag keeps it gone in the game. The floor below needs no
    change: the planner does not read hide flags, so it shows that floor's
    boulders already. *)

open Grid_geometry

type move = {
  map : string;
  from : Tile_pos.t;  (** The boulder's tile on the map file. *)
  at : Tile_pos.t;  (** Where it stands now. *)
}
(** A boulder pushed off its map tile. *)

type t = move list
(** The boulders pushed, latest first. *)

val none : t
(** No boulder pushed. *)

val pushed : t -> map:string -> player:Tile_pos.t -> Direction.t -> int -> t
(** The fork's [note_boulder_pushed]: the boulder next to [player] that way
    pushed that many tiles. A boulder already pushed keeps its map tile. *)

val fell : Grid_maps.Map_data.t -> move -> bool
(** Whether the move ended on a hole of its map: the boulder fell through. *)

val is_boulder : Grid_maps.Map_features.map_object -> bool
(** Whether the object is a Strength boulder (["pushable_boulder"]). *)

val object_tile :
  t ->
  Grid_maps.Map_data.t ->
  Grid_maps.Map_features.map_object ->
  Tile_pos.t option
(** The fork's [with_boulders_moved] for one object: where it stands, [None] for
    a pushed boulder that fell. An object that is not a pushed boulder stands on
    its map tile. *)

val back : t -> Grid_maps.Connected_maps.t -> t
(** After the player left a map: the fork's [boulders_back_after_map_change],
    the game puts its boulders back on their map tiles, except one on a floor
    switch's button (Victory Road's switch scripts keep it there) or one that
    fell. *)
