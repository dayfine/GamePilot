(** How plans write a route of map points ({!Stick_walk.Map_leg.waypoint}), the
    waypoint counterpart of {!Stick_leg_decode}'s timed [legs]
    (docs/design/Waypoint-Movement.md, "How a plan writes a route"):

    {v
    "by": "walk",
    "route": [
      {"name": "the road entry", "to": [456, 231]},
      {"name": "the 100 spot", "to": [442, 227], "radius": 12}
    ]
    v}

    Each waypoint has a [name] (for logs and failures), a map point [to] (x then
    y, whole or decimal numbers, in the game's map units) and an optional stop
    [radius] (0 when left out: only the physics' [arrive_within]). [by] is the
    {!Stick_walk.Move_method.t} the whole route is walked by: ["walk"] (when
    left out), ["run"], ["ride"], ["ride_dash"], ["glide"] or ["fly"]. Which
    methods a game walks a route by is the game's to check. *)

type t = {
  by : Stick_walk.Move_method.t;
  waypoints : Stick_walk.Map_leg.waypoint list;
}
(** A route as a plan writes it: its waypoints in order, all by one method. *)

val route : where:string -> Json_field.obj -> (t, string) result
(** Reads [route] (a list of one or more waypoints) and [by] from the object;
    its other fields are the caller's. A waypoint with a field other than
    [name], [to] and [radius] is an error. *)

val move_method_of_name : string -> Stick_walk.Move_method.t option
(** ["walk"], ["run"], ["ride"], ["ride_dash"], ["glide"], ["fly"]. *)
