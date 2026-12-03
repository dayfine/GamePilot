(** Topological waypoint-graph maps ([gamepilot-waypoint-map/1]) for 3D areas
    without a coordinate reader. *)

val format_id : string
(** The expected [format] field value: ["gamepilot-waypoint-map/1"]. *)

type point = {
  x : float;  (** Horizontal coordinate in image units (increases east). *)
  y : float;  (** Vertical coordinate in image units (increases south). *)
}
(** A 2D map position in top-down image coordinates. *)

(** Semantic role of a waypoint node. *)
type node_kind =
  | Spawn  (** Starting or respawn position. *)
  | Door  (** Area transition, doorway, or bridge exit. *)
  | Corner  (** Bend or wall anchor along a corridor. *)
  | Cutscene  (** Story trigger or scripted event spot. *)
  | Trainer  (** Trainer sightline or battle position. *)
  | Landmark  (** Named point of interest. *)

(** How a traversed edge terminates at runtime. *)
type stop_mode =
  | Wall  (** Stop when optical flow confirms a corner or wall stall. *)
  | Dialog  (** Stop when a dialog box opens. *)
  | Door  (** Stop on a door or area-transition fade. *)
  | Trainer_pan  (** Stop on a trainer-sight camera pan or dialog. *)
  | Time  (** Hold the stick for the exact compiled duration. *)

(** Optional boundary-hugging bias for an edge. *)
type wall_slide =
  | Left  (** Bias stick heading left into a boundary. *)
  | Right  (** Bias stick heading right into a boundary. *)
  | None  (** Follow the direct heading with no wall-slide bias. *)

type node = {
  id : string;  (** Unique landmark identifier within the area. *)
  pos : point;  (** Node position in image coordinates. *)
  kind : node_kind;  (** Semantic role of the node. *)
}
(** One named waypoint in an area graph. *)

type reverse_override = {
  stop : stop_mode option;  (** Override for [stop] on the reverse traversal. *)
  wall_slide : wall_slide option;
      (** Override for [wall_slide] on the reverse traversal; when [None], the
          forward [wall_slide] flips automatically. *)
  camera_yaw_deg : float option;
      (** Override for [camera_yaw_deg] on the reverse traversal. *)
  duration_scale : float option;
      (** Override for [duration_scale] on the reverse traversal. *)
  heading_override : float option;
      (** Explicit stick heading in degrees for the reverse traversal. *)
}
(** Optional overrides applied when traversing a reversible edge backwards. *)

type edge = {
  from_node : string;  (** Source node identifier. *)
  to_node : string;  (** Destination node identifier. *)
  reversible : bool;  (** Whether the compiler may traverse [to -> from]. *)
  stop : stop_mode;  (** Termination mode for forward traversal. *)
  wall_slide : wall_slide;  (** Boundary bias for forward traversal. *)
  grass : bool;  (** Whether tall grass or wild encounters lie on the edge. *)
  camera_yaw_deg : float option;
      (** Per-edge camera yaw override in degrees clockwise from north. *)
  duration_scale : float;  (** Positive multiplier for walk duration. *)
  heading_override : float option;
      (** Explicit forward stick heading in degrees, bypassing geometry. *)
  reverse : reverse_override option;
      (** Optional overrides for reverse traversal. *)
}
(** One corridor or leg connecting two nodes in the same area. *)

type t = {
  format : string;  (** Format identifier string. *)
  game : string;  (** Game identifier, e.g. ["swsh"]. *)
  area : string;  (** Area identifier, e.g. ["galar_route_2"]. *)
  units_per_sec : float;
      (** Calibration scalar: map units travelled per second (strictly
          positive). *)
  camera_yaw_deg : float;
      (** Default camera yaw clockwise from north in degrees. *)
  reference_source : string option;
      (** Optional note citing the schematic traced for this map. *)
  nodes : node list;  (** All nodes in the area, in file order. *)
  edges : edge list;  (** All edges in the area, in file order. *)
}
(** A decoded, validated waypoint-graph map for one area. *)

val flip_wall_slide : wall_slide -> wall_slide
(** Flips [Left] and [Right] for reverse traversal; [None] stays [None]. *)

val find_node : t -> string -> node option
(** Looks up a node by its identifier. *)

val distance : point -> point -> float
(** Euclidean distance between two points in map units. *)

val node_kind_to_string : node_kind -> string
(** Wire-format name of a node kind. *)

val stop_mode_to_string : stop_mode -> string
(** Wire-format name of a stop mode. *)

val wall_slide_to_string : wall_slide -> string
(** Wire-format name of a wall-slide setting. *)
