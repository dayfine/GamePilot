type point = Stick_walk.Map_leg.point = { x : float; y : float }

type waypoint = Stick_walk.Map_leg.waypoint = {
  name : string;
  pin : point;
  stop_radius : float;
}

type move = Stick_walk.Map_leg.move =
  | Arrived
  | Walk of { heading : float; hold_ms : int; correction : int }
  | Read_again
  | Off_target
  | Pin_not_read

type t = Stick_walk.Map_leg.t

let walk_physics =
  { Stick_walk.Move_physics.speed = 7.0; arrive_within = 6.; corrections = 2 }

let bearing = Stick_walk.Map_leg.bearing
let start = Stick_walk.Map_leg.start walk_physics
let next = Stick_walk.Map_leg.next
let move_text = Stick_walk.Map_leg.move_text
