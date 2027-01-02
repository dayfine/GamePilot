module Ways = Sv_ground_shape.Ways_ahead
module Legs = Sv_rules.Route_legs

type wall = { heading : float; at_ms : float }

type t = {
  nears : Way_shown.near list;  (** the last grounds, newest first *)
  on_left : wall option;  (** the last read on the left *)
  on_right : wall option;
  now_ms : float;
  camera : float;
}

let never = Float.neg_infinity

let start =
  { nears = []; on_left = None; on_right = None; now_ms = never; camera = 0. }

let grounds = 5
let recent_ms = 2_600.
let least_grounds = 3

(* A wall's end is missed in some pictures. *)
let wall_ms = 1_000.

(* In seconds of running. Beside the wall it is two or less. *)
let astray = 3.
let turn_deg = 30.
let converge_deg = 15.

(* A long gentle way down also reads as a drop, two or three seconds off. *)
let drop_near = 1.

(* Of the wall's near end, by where the player runs. *)
let off_wall_deg = 35.

(* A wall's near end may stand a little across the way. *)
let across_deg = 30.

let look t (look : Way_shown.t) =
  let read before = function
    | Some heading -> Some { heading; at_ms = look.at_ms }
    | None -> before
  in
  let nears =
    match (look.near, t.nears) with
    | Some near, last :: _ when near.at_ms <= last.at_ms -> t.nears
    | Some near, nears -> near :: nears
    | None, nears -> nears
  in
  {
    nears = List.filteri (fun i _ -> i < grounds) nears;
    on_left = read t.on_left look.walls.on_left;
    on_right = read t.on_right look.walls.on_right;
    now_ms = look.at_ms;
    camera = look.camera;
  }

let wrap = Sv_rules.Goal_route.wrap
let to_side = function Legs.Left -> -1. | Right -> 1.

(* How far to the side the wall begins, from where the camera looked: infinity
   if it is astray. [None] if the ground falls away close by before it, or if
   that side shows no wall and was mostly not seen. *)
let wall_begins side (near : Way_shown.near) =
  let aside (w : Ways.way) = to_side side *. w.turn in
  let within limit found (w : Ways.way) = w.found = found && w.at <= limit in
  let ways = List.filter (fun w -> aside w >= -.across_deg) near.ways in
  let beside = List.filter (fun w -> aside w > 0.) ways in
  let seen = List.filter (fun (w : Ways.way) -> w.found <> Unseen) beside in
  let begins =
    List.filter (within astray Blocked) ways
    |> List.map aside
    |> List.fold_left Float.min Float.infinity
  in
  let falls_before_it w = within drop_near Drop w && aside w < begins in
  if List.exists falls_before_it beside then None
  else if begins < Float.infinity then Some begins
  else if 2 * List.length seen <= List.length beside then None
  else Some Float.infinity

(* One of the readings: between two, infinity would not give a number. *)
let middle readings =
  let sorted = List.sort Float.compare readings in
  List.nth_opt sorted (List.length sorted / 2)

(* If the wall's inner edge already cuts this far across the bow (ahead of the
   camera, not behind it), the walk is aimed into the rock face, not astray. *)
let across_bow_deg = 15.
let behind_deg = 90.

let strayed_heading ~lead ~wall_at =
  if wall_at <= -.across_bow_deg && wall_at >= -.behind_deg then
    Float.min lead wall_at
  else
    let approach =
      if wall_at > -.behind_deg && wall_at < behind_deg then
        Float.min (lead +. turn_deg) (wall_at +. converge_deg)
      else lead +. turn_deg
    in
    let turned = if lead > 0. then lead else Float.max lead approach in
    Float.max turned wall_at

(* The side the wall is on counts as positive in here. *)
let kept t side wall ~lead =
  let from_camera heading = to_side side *. wrap (heading -. t.camera) in
  let is_recent (near : Way_shown.near) = t.now_ms -. near.at_ms <= recent_ms in
  let begins (near : Way_shown.near) =
    wall_begins side near
    |> Option.map (fun aside -> aside +. from_camera near.camera)
  in
  let begins = List.filter is_recent t.nears |> List.filter_map begins in
  let lead = from_camera lead in
  let kept =
    match middle begins with
    | None -> lead
    | Some _ when List.length begins < least_grounds -> lead
    | Some begins when begins = Float.infinity ->
        strayed_heading ~lead ~wall_at:(from_camera wall.heading)
    | Some begins -> Float.max lead (begins -. off_wall_deg)
  in
  wrap (t.camera +. (to_side side *. kept))

let last_read t side =
  let wall = match side with Legs.Left -> t.on_left | Right -> t.on_right in
  Option.bind wall (fun wall ->
      if t.now_ms -. wall.at_ms <= wall_ms then Some wall else None)

let wall_side (beside : Legs.beside) =
  match (beside.left, beside.right) with
  | Some Wall, Some Wall -> None
  | Some Wall, _ -> Some Legs.Left
  | _, Some Wall -> Some Legs.Right
  | _ -> None

let heading t beside ~lead =
  let on side = Option.map (fun wall -> (side, wall)) (last_read t side) in
  match Option.bind (wall_side beside) on with
  | Some (side, wall) -> kept t side wall ~lead
  | None -> lead
