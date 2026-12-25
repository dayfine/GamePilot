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
      (** The player runs straight ahead, and has drifted. [corner] is the turn
          the path itself makes before the place {!aim} turns to, right
          positive, 0 for none: {!limits} hold what the first turn takes beyond
          it. That place is the first of the list at least [limits.passed] away,
          not always the first of the list: with the player just before a
          corner, [corner] is that corner's turn. *)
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
          of the turn (about 1.9 in radius) and is never faced. When
          [Correcting], keep the sticks left, and look again. When
          [Setting_off], play no sticks left from before: they were laid for
          another heading. Ask again with a place further on. A corner of the
          path needs its next place further on, or less far round. *)
  | Nearly_there
      (** No place is left to aim at. When [Correcting], keep the sticks left.
          When [Setting_off], play none of them: the player is at the path's
          end, facing any way. *)

val aim : purpose -> Goal_walk.pose -> Sv_rules.Goal_route.point list -> t
(** From the pose the player will have when the sticks start, through all the
    places of the path still to come, or no sticks at all. The turns after the
    first are the path's own corners. None is over 225 degrees. *)
