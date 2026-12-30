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
  Sv_rules.Route_legs.beside ->
  restarted:float ->
  t_ms:float ->
  camera_turns:bool ->
  Turn_from_wall.steering ->
  Visual_stall.bands ->
  t
(** A picture of the overworld, what lies beside the way, and who has the
    sticks. [restarted] is {!Sv_motion.Walk_pose.restarted}. While the camera
    turns, only ground locked on both sides tells ({!Visual_stall}). After half
    a second without a picture, as in a battle or a scene, it begins anew. *)

val deg : t -> restarted:float -> float option
(** The turn under way, degrees right of the unturned stick. *)

val turning : t -> bool
(** Whether there is one. *)

val stands_since : t -> float option
(** Since when the ground has stood still, while a turn from a wall is under way
    and the last picture is judged {!Visual_stall.Stalled}; else [None], also
    for a picture without a reading or, unless both sides are locked, while the
    camera turns. The time can lie before the walk's own sticks were pushed. *)

val text : t -> deg:float -> string
(** The start of a log line: both bands' readings and the side of this turn. It
    ends in "at", for the caller to add the angle. *)
