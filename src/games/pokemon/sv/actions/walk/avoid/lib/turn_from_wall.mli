(** What a walk on timed sticks does when the pictures show it pressed against a
    rock or a wall ({!Visual_stall}), with no place needed: it runs back and
    aside for a moment, then on as before. It goes away from a wall on one side
    of the way alone, however often it is held up; else to the side of its last
    turn, or right, and held up again soon to the other side. Each turn at a
    wall is longer, up to three times the first; one toward a side to fall from
    is always as short as the first. It always runs, it only turns the left
    stick, and it has no say while something else steers. GamePilot's own. *)

type t
(** The turn under way, and the turns tried at this wall. *)

(** Who has the sticks on a frame. *)
type steering =
  | Own  (** The walk's own sticks, the left one pushed, in the overworld. *)
  | Dodge
      (** A dodge's turn of the left stick, which goes first: a turn under way
          ends and none begins, but standing still counts toward a stall. *)
  | Elsewhere
      (** A battle, a dialog, a scene or a stick at rest: standing still says
          nothing then, and a turn under way ends. *)

val start : t
(** No turn under way and none tried. *)

val look :
  t ->
  Sv_rules.Route_legs.beside ->
  restarted:float ->
  t_ms:float ->
  steering ->
  Visual_stall.verdict ->
  t
(** One frame's verdict, and what lies beside the way then ([restarted]:
    {!Sv_motion.Walk_pose.restarted}). A stall counts only from when the walk or
    its dodge got the sticks, from something else or from a turn, or from when
    the turn began: each has {!Visual_stall.stall_ms} to get the player loose.
*)

val same_turn : t -> t -> bool
(** Whether both have the same turn under way, or neither has one. *)

val turned_deg : t -> restarted:float -> float option
(** How far the left stick is turned now from the unturned one, in degrees
    clockwise, at most 180 to either side; none when it is not. *)
