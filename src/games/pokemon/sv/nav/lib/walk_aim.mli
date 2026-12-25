(** The sticks that bring a walk back onto its planned path from where a picture
    puts the player, without stopping: one gentle camera turn toward the next
    place of the path, then the legs through the places after it. Pushes last
    whole frames of the game, which turns the camera one step a frame. Distances
    are seconds of running. GamePilot's own. *)

type limits = {
  turn : float;
      (** the most one correction turns the camera, degrees, beside the path's own
          corner *)
  passed : float;  (** a place nearer than this is left behind *)
}
(** What a correction keeps to. *)

val limits : limits
(** 20 degrees: a sharper turn comes from a corner of the path or a wrong place
    more often than from drift; simulated walks needed 16 to 20. 1.0: nearer, a
    small error of place is a large one of bearing; chosen, not measured. *)

(** What the picture's place asks of the walk. *)
type t =
  | Sticks of Sv_rules.Walk_args.stick_move list
      (** play these instead of the ones left *)
  | Too_sharp of float
      (** The path is this many degrees off, right positive: keep the sticks
          left, and look again. *)
  | Out_of_reach of Sv_rules.Goal_route.point
      (** This place takes a turn of over 225 degrees, or lies inside the circle
          of the turn (about 1.9 in radius) and is never faced. Keep the sticks
          left, and look again; a corner of the path needs its next place
          further on, or less far round. *)
  | Nearly_there  (** no place is left to aim at: keep the sticks left *)

val aim :
  ?corner:float -> Goal_walk.pose -> Sv_rules.Goal_route.point list -> t
(** From the pose the player will have when the sticks start, running straight
    ahead, through all the places still to come, or no sticks at all. [corner] is
    the turn the path itself makes before the next place, right positive. Only
    the first turn is held to {!limits}, for what it turns beyond [corner]. *)
