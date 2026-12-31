(** What one picture tells a walk led by its legs ({!Sv_rules.Route_legs}).
    Headings are degrees, right positive, all from the same zero. GamePilot's
    own. *)

type sight = {
  landmark : string;  (** its name in the route *)
  left : float;  (** the heading to its left end *)
  right : float;  (** and to its right end *)
}
(** A landmark in view. *)

type walls = {
  on_left : float option;  (** to the right end of the wall on the left *)
  on_right : float option;  (** to the left end of the wall on the right *)
}
(** Where the way passes the walls beside it; [None]: no wall read there. *)

type near = {
  at_ms : float;  (** when it was taken *)
  camera : float;  (** where the camera looked then *)
  ways : Sv_ground_shape.Ways_ahead.way list;
      (** how far the ground goes on, by its turn from the camera *)
  grass : float;
      (** how much of the ground just ahead is grass, 0 to 1, in the picture the
          movement came with, a little newer *)
}
(** The ground close ahead, by how the picture moved. *)

type t = {
  at_ms : float;  (** when it was taken, by the daemon's clock *)
  camera : float;  (** where the camera looked: the way the player runs *)
  ground : Sv_rules.Route_legs.ground option;
      (** what the player ran on; [None] when it cannot be told *)
  sights : sight list;
  walls : walls;
  riverbed : float option;  (** the heading to its middle *)
  grass_beyond : float option;
      (** the heading to the middle of grass past other ground *)
  near : near option;  (** the newest, which may be of an earlier picture *)
  gained : float option;
      (** how far from here, in seconds of running, the player was at most in
          the last {!Sv_ground_shape.Distance_gained.kept_ms} of running, by the
          pictures: little when something holds it; [None] before it has run so
          long *)
}
(** One picture, taken while the player runs. *)

val sight_of : t -> string -> sight option
(** The landmark of this name, if it is in view. *)

val middle : sight -> float
(** The heading to its middle. *)

val halfway : float -> float -> float
(** The heading halfway between two, on the shorter way round. *)
