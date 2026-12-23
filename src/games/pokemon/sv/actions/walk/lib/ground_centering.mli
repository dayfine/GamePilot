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
  player_anchor : float;
      (** Player red backpack share in torso anchor ([0.] during a cliff fall).
      *)
}
(** Per-frame walkable-ground shares, side wall/cliff flags, and player anchor.
*)

type state
(** Smoothed lateral balance, hysteresis engagement, and cliff-fall state. *)

val initial : state
(** Unengaged balanced state at the start of a corridor leg. *)

val engaged : state -> bool
(** Whether lateral centring is currently engaged away from a wall or cliff. *)

val fell : state -> bool
(** Whether the player has been absent from the torso anchor long enough (~2 s)
    to confirm a cliff fall. *)

val step : state -> reading -> state * float
(** Updates [state] from [reading] and returns [(next, deg)] where [deg] is the
    gentle centring steering correction in degrees (positive right, negative
    left), capped at [20.] degrees, [0.] inside the balanced deadband, and
    clamped against steering into a flagged wall or cliff. *)

val clamp_away_from_hazard : reading -> float -> float
(** Blocks a requested steering angle in degrees when it would turn into a
    flagged left or right wall/cliff. *)

val safe_dodge_deg : state -> reading -> float -> float
(** Redirects a Pokémon dodge angle away from an unsafe side (flagged hazard or
    hysteresis-engaged walkable-ground asymmetry) onto the open opposite side,
    or [0.] when both sides are unsafe. *)

val camera_tap : state -> (state * Walk_camera_taps.tap) option
(** Gentle horizontal camera tap toward the open corridor when lateral asymmetry
    is strong ([|ema| >= 0.65]), capped at [180 ms] (~16 deg) total per leg so
    taps clear a boulder without whipsawing or cancelling a planned bend. *)
