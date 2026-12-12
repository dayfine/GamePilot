(** Where a steady stretch's ride is ({!Steady_ride}): two agreeing reads, each
    near the route's line, not in the sea and no farther from the last fix than
    the holds since could carry the ride. Ours: the fork never reads the
    position. *)

val band_px : float
(** How far off the route's line a read may lie and still be a position: the
    ridge's half-width plus the reader's repeat. *)

val agree_px : float
(** Two reads this close agree. *)

val reads_per_fix : int
(** Reads before a fix fails, two of them map checks. *)

val jump_slack_px : float
(** A read farther from the last fix than the holds since could cover, plus
    this, is no position: a misread on the line (the route's start, 60 px
    behind) is refused. *)

type stretch = {
  walk : Map_walk.game_steps;
  on_land : Stick_walk.Map_leg.point -> bool option;
      (** Whether the route's map shows land at the point; [None] when there is
          no map to tell. *)
  name : string;
  route : Route_course.t;
}
(** The stretch ridden: how it reads, where land is, and its line. *)

type near = {
  hint : Stick_walk.Map_leg.point;  (** the last hold's reckoned end *)
  last : Stick_walk.Map_leg.point option;
      (** the last fix; [None] for the ride's first *)
  reach : float;  (** the px the holds since the last fix could cover *)
}
(** Where a fix is looked for. *)

val fix :
  stretch -> near -> (Stick_walk.Map_leg.point, Engine_run.Failure.cause) result
(** Two agreeing reads that are positions, each refused read logged with why;
    [steady_no_fix] after {!reads_per_fix} reads. *)
