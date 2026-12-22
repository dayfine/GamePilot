(** A Pokemon Center's two floors in the shared layouts
    (LAYOUT_POKEMON_CENTER_1F and 2F, 17 of FireRed's 19 Centers), coded rather
    than mapped, so every standard Center walks the same way, as in the C++;
    routes and places reach into it as into any mapped room. Ported from the
    fork's [Overworld/PokemonFRLG_CodedRooms.{h,cpp}],
    [PokemonFRLG_PokemonCenterRoom.h] and [PokemonFRLG_OverworldMaps.cpp]. Where
    we differ: pret's warp order and people ({!Center_people}), a ["pc_front"]
    point, and the room replaces a standard Center's map. *)

open Grid_maps
open Grid_geometry

val centers : string list
(** The 17 maps that use the shared layout, by name. *)

val is_standard : string -> bool
(** Whether the map is one of {!centers}. *)

val mat : Tile_pos.t
(** (7, 8): the mat's middle tile, where the player arrives from the door and
    leaves walking south. *)

val nurse_front : Tile_pos.t
(** (7, 4): below the counter, facing the nurse at (7, 2). *)

val pc_front : Tile_pos.t
(** (11, 2): below the PC, facing north. *)

val room :
  center:string ->
  outside:Map_features.warp_destination ->
  (Map_data.t, string) result
(** The coded ground floor of [center]. Its mat lets out on [outside] (the
    town's door point). Its points are each warp's ["warp_<n>"] (the mat's, then
    the stairs (1, 6)), ["mat"], ["nurse_front"] and ["pc_front"]. [Error] for a
    map not in {!centers}. *)

val upstairs : string -> string
(** The second floor of a Center: ["PewterCity_PokemonCenter_2F"] for
    ["PewterCity_PokemonCenter_1F"]. *)

val direct_corner_front : Tile_pos.t
(** (10, 4): below the counter, facing the Direct Corner attendant at (10, 2),
    who takes a link-cable player to the Trade Center. *)

val upstairs_room : center:string -> (Map_data.t, string) result
(** The coded second floor (LAYOUT_POKEMON_CENTER_2F, the same in every standard
    Center) above [center]: the stairs (1, 6) lead down to [center]'s stairs.
    Its points are ["warp_0"] (the stairs) and ["direct_corner_front"]. [Error]
    for a map not in {!centers}. *)

(** The key of the point {!with_rooms} adds on a town's Center door. *)
type door_point =
  | Standard_center_door
      (** The town's Center door point, where the mat's warps land. *)

val door_point_name : door_point -> string
(** The point name in {!Grid_maps.Map_data.t.points} for a {!door_point}. *)

val with_rooms : Map_data.t list -> Map_data.t list
(** The maps, plus the room and its {!upstairs_room} of each standard Center
    whose door is on one of them and that is not among them (a town's first
    only), with the {!Standard_center_door} point on that door. The caller
    leaves the standard Centers' map files out. *)
