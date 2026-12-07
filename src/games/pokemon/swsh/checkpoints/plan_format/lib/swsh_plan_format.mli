(** SwSh's plan format. Walks use screen-relative legs with a required screen
    endpoint. A walk's optional ["stall_check": false] holds every leg for its
    full time instead of stopping on a motion-flow stall (a fixed-camera room
    where only the player sprite moves); it is refused with ["end": "wall"],
    which only the stall check can see. A [walk_route] names a waypoint map and
    two of its nodes ([{"map", "from", "to"}], optional ["end"] for the last
    leg's stop and ["style"]); its [from] node must be where an earlier event
    localized the player. A [herd_wooloo] event takes an optional [side]
    (["west"] or ["east"]; absent, the whole pen) to keep to one half. An end
    position, if promised, names a zone and optional spot. *)

include Engine_plan_format.Plan_format.PLAN_FORMAT with module T = Swsh_rules
