module Route = Sv_rules.Goal_route

type map = { name : string; stand : Point_map_place.stand }

let maps_read = 3

(* A picture shows the player where the sticks had them this much earlier. A
   round figure: four stick changes of one console walk took about 160 ms from
   the send to the picture. *)
let picture_late_ms = 200.

let apart (a : Sv_motion.Goal_walk.pose) (b : Sv_motion.Goal_walk.pose) =
  Route.distance { x = a.x; y = a.y } { x = b.x; y = b.y }

let nearest maps place =
  let off map = apart map.stand.player place in
  List.sort (fun a b -> Float.compare (off a) (off b)) maps
  |> List.filteri (fun i _ -> i < maps_read)

let covered maps (place : Sv_motion.Goal_walk.pose) =
  List.exists (fun map -> map.stand.player.x <= place.x) maps

(* [doubted]: a place read but not believed yet, moved on by the same sticks. *)
type t = {
  track : Sv_motion.Stick_track.t;
  doubted : Sv_motion.Stick_track.t option;
  lost : bool;
}

let start ~t_ms pose =
  {
    track = Sv_motion.Stick_track.start ~t_ms pose;
    doubted = None;
    lost = false;
  }

let sent t ~t_ms moves =
  let on track = Sv_motion.Stick_track.sent track ~t_ms moves in
  { t with track = on t.track; doubted = Option.map on t.doubted }

let lost t = { t with doubted = None; lost = true }
let best t = Option.value t.doubted ~default:t.track
let due t ~t_ms = Sv_motion.Stick_track.at (best t) t_ms

let expected t t_ms : Place_check.expected =
  match t.doubted with
  | Some track -> Lost (Some (Sv_motion.Stick_track.at track t_ms))
  | None when t.lost -> Lost None
  | None -> Walking (Sv_motion.Stick_track.at t.track t_ms)

let after t t_ms : Place_check.verdict -> t = function
  | Believed place ->
      let track = Sv_motion.Stick_track.placed (best t) ~t_ms place in
      { track; doubted = None; lost = false }
  | Unexpected place | Unconfirmed place ->
      {
        t with
        doubted = Some (Sv_motion.Stick_track.placed (best t) ~t_ms place);
      }
  | Unread _ -> t

let pose_text (p : Sv_motion.Goal_walk.pose) =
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
