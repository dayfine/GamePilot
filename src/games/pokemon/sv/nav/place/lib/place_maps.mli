(** The point maps of the ground a walk crosses: which of them to look for a
    picture in, and what those say of it together ({!Place_check}). GamePilot's
    own. *)

type map = { name : string; stand : Point_map_place.stand }
(** A map of the ground the walk crosses. *)

val nearest : map list -> Sv_motion.Goal_walk.pose -> map list
(** The three maps whose own players stood nearest, the nearest first; fewer
    when there are no more. *)

val covered : map list -> Sv_motion.Goal_walk.pose -> bool
(** Whether the maps show the ground here. They start at the one furthest left:
    the first route, Station 2 to 3, runs to the right, and its first stretch
    has none. *)

val paired :
  map list -> Wire.Camera_place.t -> (map * Wire.Camera_place.hit option) list
(** What each of these maps found in the picture, its hits in their order. *)

val place :
  maps:map list ->
  Wire.Camera_place.t ->
  (Sv_motion.Goal_walk.pose, Place_check.unread) result
(** The place this picture's maps agree on, whatever the walk expects. *)
