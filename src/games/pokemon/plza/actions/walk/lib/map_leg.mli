(** PLZA's map legs: the shared {!Stick_walk.Map_leg} at PLZA's walk. Its types
    are the shared ones, so a PLZA point is a [Stick_walk.Map_leg.point]. *)

type point = Stick_walk.Map_leg.point = { x : float; y : float }
(** A point on the full map: the frame scaled to 800 x 450. *)

type waypoint = Stick_walk.Map_leg.waypoint = {
  name : string;
  pin : point;
  stop_radius : float;
}
(** A walk's target (the fork's waypoints, PokemonLZA_AutoStoryZone1.h). *)

(** The leg's next move after a pin read ({!Stick_walk.Map_leg.move}). *)
type move = Stick_walk.Map_leg.move =
  | Arrived
  | Walk of { heading : float; hold_ms : int; correction : int }
  | Read_again
  | Off_target
  | Pin_not_read

type t = Stick_walk.Map_leg.t
(** One leg: its target and the walks so far. *)

val walk_physics : Stick_walk.Move_physics.t
(** The stick alone (no B), from PokemonLZA_AutoStoryMapLegs.cpp: 7 map pixels a
    second (the median of 35 measured legs was 6.9, the long ones 7.0; at 6.7
    every long leg overshot); within 6 (about 5 marker units) is there; two
    corrections. *)

val bearing : point -> point -> float
(** {!Stick_walk.Map_leg.bearing}: the minimap's bearing. *)

val start : point -> stop_radius:float -> t
(** {!Stick_walk.Map_leg.start} at {!walk_physics}. *)

val next : t -> point option -> t * move
(** {!Stick_walk.Map_leg.next}. *)

val move_text : move -> string
(** {!Stick_walk.Map_leg.move_text}. *)
