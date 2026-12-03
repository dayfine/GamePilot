(** Shortest-path routing and reversible stick-leg compilation over a
    {!Waypoint_map.t}. *)

type config = {
  wall_slide_bias_deg : float;
      (** Heading bias in degrees applied toward a [Left] (negative) or [Right]
          (positive) wall-slide boundary. Default: [12.0]. *)
  stop_safety_margin : float;
      (** Duration multiplier applied as a safety cap on sensor-terminated
          ([Wall], [Dialog], [Door], [Trainer_pan]) legs. Default: [1.5]. *)
}
(** Tunable parameters for route compilation. *)

val default_config : config
(** Default compilation parameters ([wall_slide_bias_deg = 12.0],
    [stop_safety_margin = 1.5]). *)

type leg = {
  from_node : string;  (** Source node identifier for this leg. *)
  to_node : string;  (** Destination node identifier for this leg. *)
  heading_deg : float;
      (** Compiled stick heading in degrees clockwise from north, normalized to
          the half-open range 0 to 360. *)
  duration_ms : int;
      (** Compiled hold duration (exact for [Time], safety-capped for
          sensor-terminated stop modes), in milliseconds. *)
  stop : Waypoint_map.stop_mode;  (** Termination condition for this leg. *)
  wall_slide : Waypoint_map.wall_slide;
      (** Effective wall-slide bias for this traversal direction. *)
  grass : bool;  (** Whether the leg traverses tall grass / encounter risk. *)
  expected_distance : float;
      (** Euclidean distance between endpoints in map units. *)
}
(** One compiled, game-agnostic walk leg along a route. *)

val normalize_deg : float -> float
(** Normalizes an angle in degrees into the half-open range 0 to 360. *)

val base_heading_deg :
  from_pos:Waypoint_map.point -> to_pos:Waypoint_map.point -> float
(** Geometric heading in degrees clockwise from north (image coordinates: [x]
    east, [y] south). *)

val compile :
  ?config:config ->
  Waypoint_map.t ->
  from_node:string ->
  to_node:string ->
  (leg list, string) result
(** Finds the shortest weighted path from [from_node] to [to_node] and compiles
    each traversed edge into a {!leg}. Returns [Ok []] when [from_node] equals
    [to_node], or [Error] if either node is unknown or no path exists. *)
