module Ways = Sv_ground_shape.Ways_ahead
module Legs = Sv_rules.Route_legs

type t = {
  nears : Way_shown.near list;  (** the last grounds, newest first *)
  left_ms : float;  (** when a wall was last read on the left *)
  right_ms : float;
  now_ms : float;
  camera : float;
}

let never = Float.neg_infinity

let start =
  { nears = []; left_ms = never; right_ms = never; now_ms = never; camera = 0. }

(* The ground is measured about three times a second. *)
let grounds = 5
let recent_ms = 2_600.
let least_grounds = 3

(* A wall's end is missed in some pictures. *)
let wall_ms = 1_000.

(* In seconds of running. Beside the wall it is two or less. *)
let astray = 3.
let turn_deg = 30.

(* Of the wall's near end, by where the player runs. *)
let off_wall_deg = 35.

(* A wall's near end may stand a little across the way. *)
let across_deg = 30.

let look t (look : Way_shown.t) =
  let read at_ms = function Some _ -> look.at_ms | None -> at_ms in
  let nears =
    match (look.near, t.nears) with
    | Some near, last :: _ when near.at_ms <= last.at_ms -> t.nears
    | Some near, nears -> near :: nears
    | None, nears -> nears
  in
  {
    nears = List.filteri (fun i _ -> i < grounds) nears;
    left_ms = read t.left_ms look.walls.on_left;
    right_ms = read t.right_ms look.walls.on_right;
    now_ms = look.at_ms;
    camera = look.camera;
  }

let wrap = Sv_rules.Goal_route.wrap
let to_side = function Legs.Left -> -1. | Right -> 1.

(* How far to the side the wall begins, from where the camera looked. *)
let wall_begins side (near : Way_shown.near) =
  let is_wall (w : Ways.way) = w.found = Blocked && w.at <= astray in
  List.filter is_wall near.ways
  |> List.map (fun (w : Ways.way) -> to_side side *. w.turn)
  |> List.filter (fun aside -> aside >= -.across_deg)
  |> List.fold_left (fun least aside -> Float.min least aside) Float.infinity

let middle readings =
  let sorted = List.sort Float.compare readings in
  List.nth_opt sorted (List.length sorted / 2)

(* The side the wall is on counts as positive in here. *)
let kept t side ~lead =
  let from_camera heading = to_side side *. wrap (heading -. t.camera) in
  let is_recent (near : Way_shown.near) = t.now_ms -. near.at_ms <= recent_ms in
  let begins (near : Way_shown.near) =
    wall_begins side near +. from_camera near.camera
  in
  let begins = List.filter is_recent t.nears |> List.map begins in
  let lead = from_camera lead in
  let kept =
    match middle begins with
    | None -> lead
    | Some _ when List.length begins < least_grounds -> lead
    | Some begins when begins = Float.infinity ->
        if lead > 0. then lead else lead +. turn_deg
    | Some begins -> Float.max lead (begins -. off_wall_deg)
  in
  wrap (t.camera +. (to_side side *. kept))

let is_read t side =
  let read_ms =
    match side with Legs.Left -> t.left_ms | Right -> t.right_ms
  in
  t.now_ms -. read_ms <= wall_ms

let wall_side (beside : Legs.beside) =
  match (beside.left, beside.right) with
  | Some Wall, Some Wall -> None
  | Some Wall, _ -> Some Legs.Left
  | _, Some Wall -> Some Legs.Right
  | _ -> None

let heading t beside ~lead =
  match wall_side beside with
  | Some side when is_read t side -> kept t side ~lead
  | Some _ | None -> lead
