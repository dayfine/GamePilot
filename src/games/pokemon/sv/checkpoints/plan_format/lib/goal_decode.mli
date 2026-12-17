(** A walk's ["goal"] ({!Sv_rules.Goal_route}): a point on the area's plane,
    walked to on the walk's own place.

    [{"plane": id, "from": [x, y], "from_heading": deg, "via": [[x, y], ...],
     "to": [x, y], "within": s, "landmarks": [{"id", "at": [x, y], "error",
     "at_deg", "image", "min_inliers", "scale"}], "approach": {"look":
     [reference...], "keyframe": gate, "walk_in_ms": ms}, "hazards": [{"id",
     "kind": "rock" | "drop" | "wall", "points": [[x, y], ...], "note"}]}];
    [plane] names the plane file the points, landmarks and hazards come from
    (copied as the plane has them), [from] defaults to [[0, 0]] heading 0,
    [within] to 1. *)

val walk_goal :
  where:string ->
  Json_field.obj ->
  wild:Sv_rules.Walk_args.wild ->
  (Sv_rules.Goal_route.t option, string) result
(** The ["goal"] object, needing ["wild": "flee_and_go"]; [None] without one. *)
