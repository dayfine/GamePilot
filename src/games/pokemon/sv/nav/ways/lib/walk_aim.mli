(** The sticks that bring a walk back onto its planned path from where a picture
    puts the player, on the way or from a stand: one gentle camera turn toward
    the next place of the path, then the legs through the places after it.
    Pushes last whole frames of the game, which turns the camera one step a
    frame. Distances are seconds of running. GamePilot's own. *)

type limits = {
  turn : float;
      (** the most a correction on the way turns first, degrees, beside the
          path's own corner *)
  passed : float;  (** a place nearer than this is left behind *)
}
(** What a correction keeps to. *)

val limits : limits
(** 20 degrees, beside the path's own corner: a sharper turn comes from a wrong
    place more often than from drift; simulated walks needed 16 to 20. 1.0:
    nearer, a small error of place is a large one of bearing; chosen, not
    measured. *)

(** Why the sticks are asked for. *)
type purpose =
  | Correcting of { corner : float }
      (** The player runs straight ahead, and has drifted. [corner] is the
          path's own turn, right positive, before the first place at least
          [limits.passed] away, the one {!aim} turns to; 0 for none. {!limits}
          hold what the first turn takes beyond it. *)
  | Setting_off
      (** The player stands, as after a battle, and may face any way: their
          place and heading were just read, so the first turn may be as long as
          any. *)

(** What the picture's place asks of the walk. *)
type t =
  | Sticks of Sv_rules.Walk_args.stick_move list
      (** play these instead of the ones left *)
  | Too_sharp of float
      (** Only when [Correcting]: the path is this many degrees off, right
          positive. Keep the sticks left, and look again. *)
  | Out_of_reach of Sv_rules.Goal_route.point
      (** This place takes a turn of over 225 degrees, or lies inside the circle
          of the turn (about 1.9 in radius). [Correcting]: keep the sticks left,
          and look again. [Setting_off]: play none of them, they were laid for
          another heading, and ask with a place further on. *)
  | Nearly_there
      (** No place is left to aim at. When [Correcting], keep the sticks left.
          When [Setting_off], play none of them: the player is at the path's
          end, facing any way. *)

val aim :
  purpose -> Sv_motion.Goal_walk.pose -> Sv_rules.Goal_route.point list -> t
(** From the pose the player will have when the sticks start, through all the
    places of the path still to come, or no sticks at all. The turns after the
    first are the path's own corners. None is over 225 degrees. *)

val through :
  before:float * float ->
  Sv_motion.Goal_walk.pose ->
  Sv_rules.Goal_route.point list ->
  (Sv_rules.Walk_args.stick_move list, Sv_rules.Goal_route.point) result
(** The same legs from this pose through every place, however sharp the first
    turn; [Error] with the first place that is {!Out_of_reach}. [before] is the
    left stick up to then. *)

type turn = {
  push : float;  (** of the right stick, right positive *)
  hold_ms : int;  (** whole frames of the game *)
  degrees : float;  (** the camera's turn by then, right positive *)
}
(** One gentle turn of the camera. *)

val turn : float -> turn option
(** The turn nearest to so many degrees; [None] when that is no frame. *)

val ms_of_frames : int -> int
(** How long so many frames of the game are. *)

val off_course : Sv_motion.Goal_walk.pose -> Sv_rules.Goal_route.point -> float
(** How many degrees right of the camera's direction the place lies. *)
