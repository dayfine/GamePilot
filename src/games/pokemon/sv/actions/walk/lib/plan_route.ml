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

<<<<<<< HEAD
let walk ?start (steps : Map_walk.game_steps) ~name ~by waypoints =
  let budget = Map_check_budget.create () in
  let read_on_map = Map_check_budget.counted budget ~name steps.read_on_map in
  let walked =
    Map_walk.walk_route
      ?start:(Option.map of_point start)
      ~confirm:(confirm_names waypoints) { steps with read_on_map } ~name
      ~by:(of_travel by)
      (List.map of_waypoint waypoints)
  in
  steps.log (Printf.sprintf "SV %s: %s" name (Map_check_budget.summary budget));
  walked
=======
let walk ?start steps ~name ~by waypoints =
  Map_walk.walk_route
    ?start:(Option.map of_point start)
    ~confirm:(confirm_names waypoints) steps ~name ~by:(of_travel by)
    (List.map of_waypoint waypoints)
>>>>>>> origin/main
