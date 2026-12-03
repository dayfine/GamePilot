let format_id = "gamepilot-waypoint-map/1"

type point = { x : float; y : float }
type node_kind = Spawn | Door | Corner | Cutscene | Trainer | Landmark
type stop_mode = Wall | Dialog | Door | Trainer_pan | Time
type wall_slide = Left | Right | None
type node = { id : string; pos : point; kind : node_kind }

type reverse_override = {
  stop : stop_mode option;
  wall_slide : wall_slide option;
  camera_yaw_deg : float option;
  duration_scale : float option;
  heading_override : float option;
}

type edge = {
  from_node : string;
  to_node : string;
  reversible : bool;
  stop : stop_mode;
  wall_slide : wall_slide;
  grass : bool;
  camera_yaw_deg : float option;
  duration_scale : float;
  heading_override : float option;
  reverse : reverse_override option;
}

type t = {
  format : string;
  game : string;
  area : string;
  units_per_sec : float;
  camera_yaw_deg : float;
  reference_source : string option;
  nodes : node list;
  edges : edge list;
}

let flip_wall_slide = function Left -> Right | Right -> Left | None -> None

let find_node map id =
  List.find_opt (fun (node : node) -> String.equal node.id id) map.nodes

let distance a b = Float.hypot (b.x -. a.x) (b.y -. a.y)

let node_kind_to_string = function
  | Spawn -> "spawn"
  | Door -> "door"
  | Corner -> "corner"
  | Cutscene -> "cutscene"
  | Trainer -> "trainer"
  | Landmark -> "landmark"

let stop_mode_to_string = function
  | Wall -> "wall"
  | Dialog -> "dialog"
  | Door -> "door"
  | Trainer_pan -> "trainer_pan"
  | Time -> "time"

let wall_slide_to_string = function
  | Left -> "left"
  | Right -> "right"
  | None -> "none"
