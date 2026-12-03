(** Offline standalone SVG renderer for {!Waypoint_map.t} graphs and compiled
    routes. *)

val render : ?route:Route_compiler.leg list -> Waypoint_map.t -> string
(** Renders [map] to a standalone SVG string, optionally overlaying a compiled
    [route] with directional arrows, headings, and durations. *)
