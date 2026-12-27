(** The path that leads a walk on in its direction while no picture says where
    the player is: straight, the camera left as it is, so that the dodge sees
    what comes. GamePilot's own. *)

val path :
  Sv_motion.Goal_walk.pose ->
  course:float ->
  free:(Planned_path.t -> bool) ->
  Planned_path.t option
(** From here at the heading [course], or a little aside of it, the longest run
    that is [free] and near enough to where the camera looks; a short one where
    it shows none. [None] when there is no such run. *)

val ahead : Sv_motion.Goal_walk.pose -> Planned_path.t
(** Straight on where the camera looks. *)

val longest_ms : int
(** How long {!ahead} runs, and the longest run of {!path}. *)

val free :
  Ground_room.ground ->
  runs:Planned_path.runs ->
  since_ms:float ->
  Planned_path.t ->
  bool
(** Whether the path keeps off every rock, wall and drop known, wherever the
    player may be by now: its start is counted from a place believed so long
    ago. The start counts too, so close beside a rock none is free, not even
    away from it. Never for a path that cannot be run. *)
