(** A walk's [route] written as its shape (dev/maps/sv_route_legs.py): a [from]
    point and [offsets], each the next point as [[dx, dy]] map px from the one
    before, all with the stop [radius] but where a point gives its own
    ([[x, y, radius]], [[dx, dy, radius]]); a [name] names the points
    [<name>_01], [<name>_02], ... in order. *)

val waypoints : where:string -> Json_field.obj -> (Yojson.Safe.t, string) result
(** The route object's points as a plan lists them inline
    ({!Engine_plan_format.Waypoint_route_decode}): [{"name", "to", "radius"}]
    each; [where] prefixes its errors (["...args.route."]). *)
