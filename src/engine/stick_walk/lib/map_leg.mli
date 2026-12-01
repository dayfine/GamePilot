(** A walk to a point on a game's map, planned from one position read at a time:
    the bearing to the target, a hold for the distance at the move's speed, a
    read again, a correction. Ported from PLZA's
    PokemonLZA_AutoStoryMapLegs.cpp/.h (its bearing between two map points and
    its leg); the game's speed and thresholds, there fixed for PLZA's walk, come
    from a {!Move_physics.t}. *)

type point = { x : float; y : float }
(** A point on a north-up map, in the game's map units (PLZA: the frame scaled
    to 800 x 450, a map point of the fork's PokemonLZA_MapPoint.h). *)

type waypoint = { name : string; pin : point; stop_radius : float }
(** A walk's target (the fork's waypoints, PokemonLZA_AutoStoryZone1.h). *)

val bearing : point -> point -> float
(** [bearing from to]: the compass bearing, degrees clockwise from north (0 up,
    90 right), 0 to under 360. *)

(** The leg's next move after a pin read. *)
type move =
  | Arrived  (** within the stop radius of the target *)
  | Walk of { heading : float; hold_ms : int; correction : int }
      (** face [heading] and walk [hold_ms]; [correction] 0 for the first walk
      *)
  | Read_again  (** no pin: look at the map once more *)
  | Off_target  (** still off after the walk and two corrections *)
  | Pin_not_read  (** no pin twice in a row *)

type t
(** One leg: its target and the walks so far. *)

val start : Move_physics.t -> point -> stop_radius:float -> t
(** A leg to the point by a move of that physics. Within the physics'
    [arrive_within] of it is there; within [stop_radius] is there too, unless
    the pin is short of the target along the last walk's way. *)

val next : t -> point option -> t * move
(** The move after a pin read ([None]: not read). A walk's hold is the distance
    over the physics' [speed]. After the first walk and [corrections] more, a
    read still off is [Off_target]. *)

val move_text : move -> string
(** "arrived", "walk 254 deg", "correction 1: walk 253 deg", "read again", "off
    target", "pin not read": as the fork's tests describe them. *)
