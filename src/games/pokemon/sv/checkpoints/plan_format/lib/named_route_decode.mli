(** A walk's ["route"] given as a name, ["station-2-to-3"]: the route in the
    program's file of that name, which says itself what leads the walk, its legs
    ({!Route_legs_decode}) or its places ({!Goal_route_decode}). GamePilot's
    own. *)

val path :
  where:string ->
  string ->
  Json_field.obj ->
  (Sv_rules.Walk_args.path, string) result
(** From the name and the walk's fields. A minimap route's own fields beside it
    are an [Error], as is a name of anything but small letters, digits and
    ["-"]. *)

val check :
  where:string ->
  by:Sv_rules.Walk_args.travel ->
  until:Sv_rules.Walk_args.until option ->
  wild:Sv_rules.Walk_args.wild ->
  Sv_rules.Walk_args.path ->
  (unit, string) result
(** Refuses such a path but on foot, with [Flee_and_go] and ended by a
    directional [Dialog_race] or by [Dialog_if_any]. *)
