type point = { right : float; ahead : float; rise : float }
type camera = { behind : float; height : float }

(* Below this share of points in agreement the move itself may be wrong. *)
let trusted_share = 0.85

(* Looking further up, the picture shows no ground beside the feet. *)
let least_tilt = -14.

(* Where the floor by the feet is looked for, from the camera. *)
type by_feet = { aside : float; from : float; until : float; least : int }

let by_feet = { aside = 0.5; from = 0.35; until = 1.; least = 3 }

(* The camera's height as measured, by the one its tilt gives it. *)
type height_share = { lowest : float; highest : float }

let height_share = { lowest = 0.7; highest = 1.4 }
let least_height = 0.02

(* From the player; what lies outside is not asked for or too rough. *)
let behind_player = -0.3
let farthest = 5.

type level = { side : float; along : float; below : float; low : bool }

let levelled dip ((p : Space.vector), low) =
  {
    side = p.x;
    along = (p.z *. cos dip) -. (p.y *. sin dip);
    below = (p.y *. cos dip) +. (p.z *. sin dip);
    low;
  }

let floor_by_feet points =
  let near =
    List.filter
      (fun p ->
        p.low
        && Float.abs p.side < by_feet.aside
        && p.along > by_feet.from && p.along < by_feet.until)
      points
  in
  if List.length near < by_feet.least then None
  else Middle_value.median (List.map (fun p -> p.below) near)

let believable camera height =
  let share = height /. camera.height in
  height > least_height
  && share >= height_share.lowest
  && share <= height_share.highest

let from_feet camera height p =
  let ahead = p.along -. camera.behind in
  if ahead > behind_player && Float.hypot p.side ahead < farthest then
    Some { right = p.side; ahead; rise = height -. p.below }
  else None

let of_seen ~camera_at (seen : Seen_points.t) =
  let tilt = Space.degrees seen.move.dip in
  if seen.share < trusted_share || tilt <= least_tilt then None
  else
    let points = List.map (levelled seen.move.dip) seen.points
    and camera = camera_at tilt in
    match floor_by_feet points with
    | Some height when believable camera height ->
        Some (List.filter_map (from_feet camera height) points)
    | Some _ | None -> None
