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

let steady_names waypoints =
  List.filter_map
    (fun (w : Sv_rules.Walk_args.waypoint) ->
      if w.steady then Some w.name else None)
    waypoints

let aim_names waypoints =
  List.filter_map
    (fun (w : Sv_rules.Walk_args.waypoint) ->
      if w.aim then Some w.name else None)
    waypoints

let walk ?start ?(start_unread = false) ?ride_speed ?rider ?steady
    (steps : Map_walk.game_steps) ~name ~by waypoints =
  let budget = Map_check_budget.create () in
  let read_on_map = Map_check_budget.counted budget ~name steps.read_on_map in
  let start = Option.map of_point start in
  let confirm = confirm_names waypoints in
  let aim = aim_names waypoints in
  let steady =
    Option.map
      (fun steps : Steady_ride.points ->
        { names = steady_names waypoints; steps })
      steady
  in
  let steps = { steps with read_on_map } in
  let by = of_travel by in
  let waypoints = List.map of_waypoint waypoints in
  let walked =
    match rider with
    | Some rider ->
        Steered_route.walk_route ?start ~start_unread ?ride_speed ~confirm ~aim
          ?steady
          steps rider ~name ~by waypoints
    | None ->
        Map_walk.walk_route ?start ~start_unread ~confirm steps ~name ~by
          waypoints
  in
  steps.log (Printf.sprintf "SV %s: %s" name (Map_check_budget.summary budget));
  walked
