(** Hysteresis-damped lateral ground centring over walkable-floor shares and
    side cliff/wall flags. Steers gently toward the more open side while staying
    silent in the balanced deadband and never turning into a flagged hazard.
    GamePilot's own. *)

type reading = {
  left_walkable : float;  (** Left lower-sector walkable share, in [0..1]. *)
  center_walkable : float;
      (** Centre lower-sector walkable share, in [0..1]. *)
  right_walkable : float;  (** Right lower-sector walkable share, in [0..1]. *)
  left_hazard : bool;  (** Whether a wall or cliff drop borders the left. *)
  right_hazard : bool;  (** Whether a wall or cliff drop borders the right. *)
}
(** Per-frame walkable-ground shares and side wall/cliff flags. *)

type state
(** Smoothed lateral balance and hysteresis engagement. *)

val initial : state
(** Unengaged balanced state at the start of a corridor leg. *)

val engaged : state -> bool
(** Whether lateral centring is currently engaged away from a wall or cliff. *)

val step : state -> reading -> state * float
(** Updates [state] from [reading] and returns [(next, deg)] where [deg] is the
    gentle centring steering correction in degrees (positive right, negative
    left), capped at [20.] degrees, [0.] inside the balanced deadband, and
    clamped against steering into a flagged wall or cliff. *)

val clamp_away_from_hazard : reading -> float -> float
(** Blocks a requested steering angle in degrees when it would turn into a
    flagged left or right wall/cliff. *)

val only_a_side_is_clear : reading -> bool
(** Whether the way ahead is not clear and that on a side, or on both, is: under
    [0.45] of the centre is ground to run on, and at least that much of a side.
*)
