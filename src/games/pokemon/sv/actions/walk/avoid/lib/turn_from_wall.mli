(** What a walk on timed sticks does when the pictures show it pressed against a
    rock or a wall ({!Visual_stall}), with no place needed: it runs back and
    aside for a moment, then on as before. Held up again soon, it tries the
    other side for longer, up to three times the first turn. It always runs, it
    only turns the left stick, and it has no say while something else steers.
    GamePilot's own. *)

type t
(** The turn under way, and the turns tried at this wall. *)

(** Who has the sticks on a frame. *)
type steering =
  | Own  (** The walk's own sticks, the left one pushed, in the overworld. *)
  | Elsewhere
      (** The dodge, a battle, a dialog, a scene or a stick at rest: standing
          still says nothing then, and a turn under way ends. *)

val start : t
(** No turn under way and none tried. *)

val look :
  t -> restarted:float -> t_ms:float -> steering -> Visual_stall.verdict -> t
(** One frame's verdict ([restarted]: {!Sv_motion.Walk_pose.restarted}). A stall
    counts only from when the walk got its own sticks back, from something else
    or from a turn, or from when the turn began: each has
    {!Visual_stall.stall_ms} to get the player loose. *)

val turned_deg : t -> restarted:float -> float option
(** How far the left stick is turned now from the unturned one, in degrees
    clockwise, at most 180 to either side; none when it is not. *)
