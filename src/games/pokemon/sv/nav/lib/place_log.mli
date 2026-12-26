(** The player's places read in point maps while a walk runs, for its log only:
    which maps to look in, what to make of each picture ({!Place_check}) and the
    line that says so. GamePilot's own. *)

type map = { name : string; stand : Point_map_place.stand }
(** A map of the ground the walk crosses. *)

val nearest : map list -> Goal_walk.pose -> map list
(** The three maps whose own players stood nearest, the nearest first; fewer
    when there are no more. *)

val after_misses :
  map list -> Goal_walk.pose -> course:float -> misses:int -> map list
(** {!nearest}, and after this many misses in a row three more along the way
    run, [course], by turns behind and ahead: the count may be some seconds off.
*)

val near_the_count : Goal_walk.pose -> Goal_walk.pose -> bool
(** Whether a place read is so near the counted one that the maps nearest the
    count are the ones to look in. *)

val covered : map list -> Goal_walk.pose -> bool
(** Whether the maps show the ground here. They start at the one furthest left:
    the first route, Station 2 to 3, runs to the right, and its first stretch
    has none. *)

type t
(** The walk's place as the sticks and the pictures so far tell it. *)

val start : t_ms:float -> Goal_walk.pose -> t
(** A walk from this place, standing, at this daemon time. *)

val sent : t -> t_ms:float -> Sv_rules.Walk_args.stick_move list -> t
(** These moves went out at this daemon time, in the place of the ones left. *)

val lost : t -> t
(** The sticks do not tell the place from here on, as after a flee. *)

val due : t -> t_ms:float -> Goal_walk.pose
(** Where the player should be at this time: what to choose the maps by. *)

val place : maps:map list -> Wire.Camera_place.t -> Goal_walk.pose option
(** The place this picture's maps agree on, whatever the walk expects. *)

val tilt : maps:map list -> Wire.Camera_place.t -> float option
(** How far down the camera looks in this picture, as its maps have it. *)

val read : t -> maps:map list -> Wire.Camera_place.t -> t * string
(** What one picture tells, its hits in the order of [maps], and its log line. A
    believed place moves the count there; one the walk did not expect waits for
    the next picture to bear it out. *)
