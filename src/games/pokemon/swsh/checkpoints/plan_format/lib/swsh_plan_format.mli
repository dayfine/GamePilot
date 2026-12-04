(** SwSh's plan format. Walks use screen-relative legs with a required screen
    endpoint. A [walk_route] names a waypoint map and two of its nodes
    ([{"map", "from", "to"}], optional ["end"] for the last leg's stop and
    ["style"]); its [from] node must be where an earlier event localized the
    player. An end position, if promised, names a zone and optional spot. *)

include Engine_plan_format.Plan_format.PLAN_FORMAT with module T = Swsh_rules
