type point = { x : float; y : float }

type landmark = {
  id : string;
  at : point;
  error : float;
  reference : Keyframe_gate.reference;
  at_deg : float;
  range_s : float option;
  range_sd : float option;
}

type approach = {
  look : Keyframe_gate.reference list;
  gate : Keyframe_gate.t;
  walk_in_ms : int;
}

type hazard_kind = Rock | Drop | Wall
type hazard = { id : string; kind : hazard_kind; points : point list }

let hazard_kind_of_name = function
  | "rock" -> Some Rock
  | "drop" -> Some Drop
  | "wall" -> Some Wall
  | _ -> None

type t = {
  from : point;
  from_heading : float;
  via : point list;
  goal : point;
  within : float;
  landmarks : landmark list;
  approach : approach option;
  hazards : hazard list;
}

(* The key-frame probe matches 8 pictures at most. *)
let most_pictures = 8

(* The walk may run this much longer than the straight way. *)
let slack = 1.5
let ms_per_s = 1000.
let half_turn = 180.

let check t =
  let looks =
    match t.approach with
    | Some a -> List.length a.look + List.length a.gate.references
    | None -> 0
  in
  if not (t.within > 0.) then Error "within must be above 0"
  else if List.exists (fun l -> l.error < 0.) t.landmarks then
    Error "a landmark's error must not be negative"
  else if List.length t.landmarks > most_pictures then
    Error "8 landmarks at most"
  else if looks > most_pictures then
    Error "the approach's look and gate pictures are 8 at most"
  else if List.exists (fun h -> List.length h.points < 2) t.hazards then
    Error "a hazard needs 2 points at least"
  else
    match t.approach with
    | Some a when a.walk_in_ms <= 0 -> Error "walk_in_ms must be above 0"
    | _ -> Ok t

let distance a b = Float.hypot (b.x -. a.x) (b.y -. a.y)
let bearing a b = Float.atan2 (b.x -. a.x) (b.y -. a.y) *. half_turn /. Float.pi

let wrap d =
  let r = Float.rem d (2. *. half_turn) in
  if r > half_turn then r -. (2. *. half_turn)
  else if r <= -.half_turn then r +. (2. *. half_turn)
  else r

let length t =
  let rec go from acc = function
    | [] -> acc
    | p :: rest -> go p (acc +. distance from p) rest
  in
  go t.from 0. (t.via @ [ t.goal ])

let time_limit_ms t = slack *. length t *. ms_per_s
let point_text p = Printf.sprintf "(%.1f, %.1f)" p.x p.y

let to_string t =
  Printf.sprintf
    "goal %s via %d point(s), within %.1f s, %d landmark(s), %d hazard(s)%s"
    (point_text t.goal) (List.length t.via) t.within (List.length t.landmarks)
    (List.length t.hazards)
    (match t.approach with Some _ -> ", approach" | None -> "")
