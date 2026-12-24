(** The sticks that bring a walk back onto its planned path from where a picture
    puts the player, without stopping: one gentle camera turn toward the next
    place of the path, then the legs through the places after it. Pushes last
    whole frames of the game, which turns the camera one step a frame. Distances
    are seconds of running. GamePilot's own. *)

type limits = {
  turn : float;  (** the most one correction turns the camera, degrees *)
  passed : float;  (** a place nearer than this is left behind *)
}
(** What a correction keeps to. *)

val limits : limits
(** 20 degrees: a sharper turn comes from a corner of the path or a wrong place
    more often than from drift. 1.0: nearer, a small error of place is a large
    one of bearing. *)

(** What the picture's place asks of the walk. *)
type t =
  | Sticks of Sv_rules.Walk_args.stick_move list
      (** play these instead of the ones left *)
  | Too_sharp of float
      (** The path is this many degrees off, right positive: keep the sticks
          left, and look again. *)
  | Nearly_there  (** no place is left to aim at: keep the sticks left *)

val aim : Goal_walk.pose -> Sv_rules.Goal_route.point list -> t
(** From the pose the player will have when the sticks start, running straight
    ahead, through the places of the path still to come. Only the first turn is
    held to {!limits}: the later ones are the path's own corners. *)
