(** A planned walk's turn from a rock or a wall it is pressed against:
    {!Turn_from_wall} over {!Visual_stall}, kept from picture to picture while
    the walk's sticks change. It plays over them, and they go on after it from
    where the player is then. GamePilot's own. *)

type t
(** The ground's motion so far and the turn under way. *)

val start : t
(** Nothing read and no turn. *)

val look :
  t ->
  restarted:float ->
  t_ms:float ->
  Turn_from_wall.steering ->
  Visual_stall.bands ->
  t
(** A picture of the overworld, and who has the sticks on it, the unturned one
    turned so far in all ({!Sv_motion.Walk_pose.restarted}). After half a second
    without one, as in a battle or a scene, it begins anew. *)

val deg : t -> restarted:float -> float option
(** The turn under way, degrees right of the unturned stick. *)

val turning : t -> bool
(** Whether there is one. *)

val stands_since : t -> float option
(** Since when the ground is still though the sticks push, told once it makes
    the walk turn from a wall and while that turn lasts; [None] when it moves.
*)

val text : t -> deg:float -> string
(** The side of this turn and both bands' readings, for the log. *)
