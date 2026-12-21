(** A walk's route path as a plan writes it ({!Walk_decode}): a [map], an
    optional [start] (with [start_unread]), a ride's [dash_from_px] and
    [ride_speed], and the [route]'s waypoints
    ({!Engine_plan_format.Waypoint_route_decode}), each with SV's own optional
    ["confirm": true], ["steady": true] and ["aim": true]; or the [route] as its
    shape, a start and offsets ({!Route_offsets_decode}). *)

val route_path :
  where:string -> Json_field.obj -> (Sv_rules.Walk_args.path, string) result
(** The [Route] path of a walk's args; [where] prefixes its errors. *)

val check_steady :
  where:string ->
  by:Sv_rules.Walk_args.travel ->
  Sv_rules.Walk_args.path ->
  (unit, string) result
(** A walk's ["steady": true] waypoints only on a ride ([by] ["ride"]): on foot
    is slow already, and a dash is the opposite of steady. *)

val check_aim :
  where:string ->
  by:Sv_rules.Walk_args.travel ->
  Sv_rules.Walk_args.path ->
  (unit, string) result
(** A walk's ["aim": true] waypoints only on a ride ([by] ["ride"]): an aim hold
    is timed at the ride's speed. *)

val check_ride :
  where:string ->
  Json_field.obj ->
  by:Sv_rules.Walk_args.travel ->
  Sv_rules.Walk_args.path ->
  (unit, string) result
(** A walk's [dash_from_px] and [ride_speed] only on a ride along a route, and
    not both. *)
