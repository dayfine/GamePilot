type told =
  | Believed of {
      place : Sv_motion.Goal_walk.pose;
      due : Sv_motion.Goal_walk.pose;
    }
  | Unexpected of {
      place : Sv_motion.Goal_walk.pose;
      due : Sv_motion.Goal_walk.pose;
    }
  | Unread of Place_check.unread

let apart (a : Sv_motion.Goal_walk.pose) (b : Sv_motion.Goal_walk.pose) =
  Sv_rules.Goal_route.distance { x = a.x; y = a.y } { x = b.x; y = b.y }

let pose_text (p : Sv_motion.Goal_walk.pose) =
  Printf.sprintf "right %.2f ahead %.2f turn %.1f" p.x p.y p.heading

let told_text told =
  let judged word place ~due =
    Printf.sprintf "%s %s, %.2f from the sticks' count" word (pose_text place)
      (apart due place)
  in
  match told with
  | Believed { place; due } -> judged "believed" place ~due
  | Unexpected { place; due } -> judged "unexpected" place ~due
  | Unread Few_clear_maps -> "unread, fewer than two clear maps"
  | Unread Maps_disagree -> "unread, the maps disagree"

let hit_text ((map : Place_maps.map), hit) =
  match (hit : Wire.Camera_place.hit option) with
  | None -> map.name ^ " none"
  | Some h ->
      Printf.sprintf "%s %d points, rival %d of %d" map.name h.inliers h.rival
        h.matched

let line ~maps (seen : Wire.Camera_place.t) told =
  Printf.sprintf "place at %.0f ms (frame %d): %s [%s]" seen.t_ms seen.seq
    (told_text told)
    (Place_maps.paired maps seen |> List.map hit_text |> String.concat "; ")
