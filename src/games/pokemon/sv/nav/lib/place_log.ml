module Route = Sv_rules.Goal_route

type map = { name : string; stand : Point_map_place.stand }

let maps_read = 3

(* A picture shows the player where the sticks had them this much earlier. A
   round figure: four stick changes of one console walk took about 160 ms from
   the send to the picture. *)
let picture_late_ms = 200.

let apart (a : Goal_walk.pose) (b : Goal_walk.pose) =
  Route.distance { x = a.x; y = a.y } { x = b.x; y = b.y }

let nearest maps place =
  let off map = apart map.stand.player place in
  List.sort (fun a b -> Float.compare (off a) (off b)) maps
  |> List.filteri (fun i _ -> i < maps_read)

(* Maps so far off either way still read the place of a count that is 2 to 4
   off, on recorded walks. *)
let widen_by = 2.5
let sides = 2
let half_turn = 180.

let moved_along course by (p : Goal_walk.pose) : Goal_walk.pose =
  let angle = course *. Float.pi /. half_turn in
  { p with x = p.x +. (by *. sin angle); y = p.y +. (by *. cos angle) }

(* Behind first: what holds the player leaves the count ahead. *)
let after_misses maps place ~course ~misses =
  let near = nearest maps place in
  if misses <= 0 then near
  else
    let by = if misses mod sides = 1 then -.widen_by else widen_by in
    let others = List.filter (fun map -> not (List.memq map near)) maps in
    near @ nearest others (moved_along course by place)

let count_holds_within = 1.
let near_the_count due place = apart due place <= count_holds_within

let covered maps (place : Goal_walk.pose) =
  List.exists (fun map -> map.stand.player.x <= place.x) maps

(* [doubted]: a place read but not believed yet, moved on by the same sticks. *)
type t = { track : Stick_track.t; doubted : Stick_track.t option; lost : bool }

let start ~t_ms pose =
  { track = Stick_track.start ~t_ms pose; doubted = None; lost = false }

let sent t ~t_ms moves =
  let on track = Stick_track.sent track ~t_ms moves in
  { t with track = on t.track; doubted = Option.map on t.doubted }

let lost t = { t with doubted = None; lost = true }
let best t = Option.value t.doubted ~default:t.track
let due t ~t_ms = Stick_track.at (best t) t_ms

let expected t t_ms : Place_check.expected =
  match t.doubted with
  | Some track -> Lost (Some (Stick_track.at track t_ms))
  | None when t.lost -> Lost None
  | None -> Walking (Stick_track.at t.track t_ms)

let after t t_ms : Place_check.verdict -> t = function
  | Believed place ->
      let track = Stick_track.placed (best t) ~t_ms place in
      { track; doubted = None; lost = false }
  | Unexpected place | Unconfirmed place ->
      { t with doubted = Some (Stick_track.placed (best t) ~t_ms place) }
  | Unread _ -> t

let pose_text (p : Goal_walk.pose) =
  Printf.sprintf "right %.2f ahead %.2f turn %.1f" p.x p.y p.heading

let verdict_text ~due (verdict : Place_check.verdict) =
  let place word p =
    Printf.sprintf "%s %s, %.2f from the sticks' count" word (pose_text p)
      (apart due p)
  in
  match verdict with
  | Believed p -> place "believed" p
  | Unexpected p -> place "unexpected" p
  | Unconfirmed p -> place "unconfirmed" p
  | Unread Few_clear_maps -> "unread, fewer than two clear maps"
  | Unread Maps_disagree -> "unread, the maps disagree"

let hit_text (map, hit) =
  match (hit : Wire.Camera_place.hit option) with
  | None -> map.name ^ " none"
  | Some h ->
      Printf.sprintf "%s %d points, rival %d of %d" map.name h.inliers h.rival
        h.matched

(* A daemon answers one hit per map; more or fewer pair as far as they go. *)
let rec paired maps hits =
  match (maps, hits) with
  | map :: maps, hit :: hits -> (map, hit) :: paired maps hits
  | _ -> []

let reading (map, hit) =
  Option.map
    (fun (hit : Wire.Camera_place.hit) ->
      { Place_check.place = Point_map_place.player map.stand hit.camera; hit })
    hit

let readings ~maps (seen : Wire.Camera_place.t) =
  List.filter_map reading (paired maps seen.hits)

let tilt ~maps seen = Place_check.tilt (readings ~maps seen)

let place ~maps seen =
  match Place_check.judge (Lost None) (readings ~maps seen) with
  | Believed place | Unexpected place | Unconfirmed place -> Some place
  | Unread _ -> None

let read t ~maps (seen : Wire.Camera_place.t) =
  let t_ms = seen.t_ms -. picture_late_ms in
  let hits = paired maps seen.hits in
  let verdict =
    Place_check.judge (expected t t_ms) (List.filter_map reading hits)
  in
  let line =
    Printf.sprintf "place at %.0f ms (frame %d): %s [%s]" seen.t_ms seen.seq
      (verdict_text ~due:(due t ~t_ms) verdict)
      (String.concat "; " (List.map hit_text hits))
  in
  (after t t_ms verdict, line)
