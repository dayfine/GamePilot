let of_travel : Sv_rules.Walk_args.travel -> Stick_walk.Move_method.t = function
  | On_foot -> Walk
  | Ride -> Ride
  | Ride_dash -> Ride_dash

let of_point ({ x; y } : Sv_rules.Walk_args.point) : Stick_walk.Map_leg.point =
  { x; y }

let of_waypoint
    ({ name; pin = { x; y }; stop_radius; _ } : Sv_rules.Walk_args.waypoint) :
    Stick_walk.Map_leg.waypoint =
  { name; pin = { x; y }; stop_radius }

let confirm_names waypoints =
  List.filter_map
    (fun (w : Sv_rules.Walk_args.waypoint) ->
      if w.confirm then Some w.name else None)
    waypoints

let walk ?start steps ~name ~by waypoints =
  Map_walk.walk_route
    ?start:(Option.map of_point start)
    ~confirm:(confirm_names waypoints) steps ~name ~by:(of_travel by)
    (List.map of_waypoint waypoints)
