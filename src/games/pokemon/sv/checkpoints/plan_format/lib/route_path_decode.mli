(** A walk's route path as a plan writes it ({!Walk_decode}): a [map], an
    optional [start], a ride's [dash_from_px], and the [route]'s waypoints
    ({!Engine_plan_format.Waypoint_route_decode}), each with SV's own optional
    ["confirm": true]. Moved from {!Walk_decode}, with [confirm] added. *)

val route_path :
  where:string -> Json_field.obj -> (Sv_rules.Walk_args.path, string) result
(** The [Route] path of a walk's args; [where] prefixes its errors. *)
