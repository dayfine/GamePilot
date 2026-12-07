(** SwSh's plan format. Walks use screen-relative legs with a required screen
    endpoint; ["stall_check": false] is refused with ["end": "wall"], and
    ["area"] must name an area with a measured banner. A [walk_route] names a
    waypoint map and two of its nodes ([{"map", "from", "to"}], optional ["end"]
    and ["style"]); its [from] node must be where an earlier event localized the
    player. A [herd_wooloo] event takes an optional [side] (["west"] or
    ["east"]; absent, the whole pen) to keep to one half. An end position, if
    promised, names a zone and optional spot. *)

include Engine_plan_format.Plan_format.PLAN_FORMAT with module T = Swsh_rules
