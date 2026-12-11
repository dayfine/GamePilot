(** How plans write a route of map points ({!Stick_walk.Map_leg.waypoint}), the
    waypoint counterpart of {!Stick_leg_decode}'s timed [legs]
    (docs/design/Waypoint-Movement.md, "How a plan writes a route").

    Each waypoint of [route] has a [name] (for logs), a map point [to] ([x, y]
    in the game's map units) and an optional stop [radius] (default 0: only the
    physics' [arrive_within]). [by] is the {!Stick_walk.Move_method.t} of the
    whole route, ["walk"] when left out; which methods a game allows is the
    game's to check. *)

type t = {
  by : Stick_walk.Move_method.t;
  waypoints : Stick_walk.Map_leg.waypoint list;
}
(** A route as a plan writes it: its waypoints in order, all by one method. *)

val route :
  ?game_fields:string list ->
  where:string ->
  Json_field.obj ->
  (t, string) result
(** Reads [route] (a list of one or more waypoints) and [by] from the object;
    its other fields are the caller's. A waypoint with a field other than
    [name], [to], [radius] and the [game_fields] (the game reads those) is an
    error. *)
