module Failure = Engine_run.Failure
module Route_compiler = Pokemon_waypoint.Route_compiler
module Waypoint_map = Pokemon_waypoint.Waypoint_map

let ( let* ) = Result.bind
let route_failure code detail = Error (Failure.cause ~repeats:true code detail)

let map_stop : Swsh_rules.Route_stop.t -> Waypoint_map.stop_mode = function
  | Wall -> Wall
  | Dialog -> Dialog
  | Door -> Door
  | Trainer_pan -> Trainer_pan
  | Time -> Time

let with_last_stop last_stop legs =
  match (last_stop, List.rev legs) with
  | Some stop, (last : Route_compiler.leg) :: preceding ->
      List.rev ({ last with stop = map_stop stop } :: preceding)
  | _ -> legs

let compiled_legs (route : Swsh_rules.walk_route) map =
  match
    Route_compiler.compile map ~from_node:route.from_node ~to_node:route.to_node
  with
  | Error reason -> route_failure "route_compile" reason
  | Ok [] -> route_failure "route_empty" "walk_route needs two distinct nodes"
  | Ok legs when List.exists (fun (leg : Route_compiler.leg) -> leg.grass) legs
    ->
      route_failure "route_grass" "walk_route does not clear wild battles"
  | Ok legs -> Ok (with_last_stop route.last_stop legs)

let route_legs ~load_map (route : Swsh_rules.walk_route) =
  match load_map route.map with
  | Error reason -> route_failure "route_map" reason
  | Ok map -> compiled_legs route map

let leg_line map (leg : Route_compiler.leg) =
  Printf.sprintf "SwSh route %s: %s -> %s, %.0f deg, %d ms, until %s" map
    leg.from_node leg.to_node leg.heading_deg leg.duration_ms
    (Waypoint_map.stop_mode_to_string leg.stop)

let run ~load_map ~log walk (route : Swsh_rules.walk_route) =
  let* legs = route_legs ~load_map route in
  List.iter (fun leg -> log (leg_line route.map leg)) legs;
  Swsh_actions.Screen_walk.run_waypoint_legs ~style:route.route_style walk legs
