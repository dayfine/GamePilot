type region = Paldea | Kitakami | Blueberry

let region_name = function
  | Paldea -> "paldea"
  | Kitakami -> "kitakami"
  | Blueberry -> "blueberry"

let region_of_name name =
  List.find_opt (fun r -> region_name r = name) [ Paldea; Kitakami; Blueberry ]

type point = { x : float; y : float }
type place = { name : string; region : region; at : point option }
type t = { switch_to : region option; stick : float * float; hold_ms : int }

let ( let* ) = Result.bind

let point_of (p : place) =
  match p.at with
  | Some at -> Ok at
  | None -> Error (Printf.sprintf "%s has no measured map point." p.name)

let no_anchor region =
  Error
    (Printf.sprintf "%s has no anchor to fly from after a map switch."
       (region_name region))

let start ~from ~to_ ~anchor =
  let tagged switch_to p =
    Result.map (fun at -> (switch_to, at)) (point_of p)
  in
  match anchor with
  | _ when from.region = to_.region -> tagged None from
  | None -> no_anchor to_.region
  | Some anchor -> tagged (Some to_.region) anchor

let move ~(start : point) ~(target : point) =
  let dx = target.x -. start.x and dy = target.y -. start.y in
  let distance = Float.hypot dx dy in
  if distance < 0.5 then ((0., 0.), 0)
  else ((dx /. distance, dy /. distance), Float.to_int (Float.round distance))

let plan ~from ~to_ ~anchor =
  let* switch_to, start = start ~from ~to_ ~anchor in
  let* target = point_of to_ in
  let stick, hold_ms = move ~start ~target in
  Ok { switch_to; stick; hold_ms }

let to_string { switch_to; stick = x, y; hold_ms } =
  let move = Printf.sprintf "stick (%.2f, %.2f) %dms" x y hold_ms in
  match switch_to with
  | None -> move
  | Some region -> Printf.sprintf "map %s, %s" (region_name region) move
