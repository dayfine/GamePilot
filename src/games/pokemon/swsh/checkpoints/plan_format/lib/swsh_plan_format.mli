(** SwSh's plan format. Walks use screen-relative legs with a required screen
    endpoint; a walk's optional ["stall_check": false] is refused with
    ["end": "wall"]. A [walk_route] names a waypoint map and two of its nodes
    ([{"map", "from", "to"}], optional ["end"] and ["style"]); its [from] node
    must be where an earlier event localized the player. An end position, if
    promised, names a zone and optional spot. *)

include Engine_plan_format.Plan_format.PLAN_FORMAT with module T = Swsh_rules
