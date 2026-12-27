module Route = Sv_rules.Goal_route

type map = { name : string; stand : Point_map_place.stand }

let maps_read = 3

let apart (a : Sv_motion.Goal_walk.pose) (b : Sv_motion.Goal_walk.pose) =
  Route.distance { x = a.x; y = a.y } { x = b.x; y = b.y }

let nearest maps place =
  let off map = apart map.stand.player place in
  List.sort (fun a b -> Float.compare (off a) (off b)) maps
  |> List.filteri (fun i _ -> i < maps_read)

let covered maps (place : Sv_motion.Goal_walk.pose) =
  List.exists (fun map -> map.stand.player.x <= place.x) maps

(* A daemon answers one hit per map; more or fewer pair as far as they go. *)
let rec pairs maps hits =
  match (maps, hits) with
  | map :: maps, hit :: hits -> (map, hit) :: pairs maps hits
  | _ -> []

let paired maps (seen : Wire.Camera_place.t) = pairs maps seen.hits

let reading (map, hit) =
  Option.map
    (fun (hit : Wire.Camera_place.hit) ->
      { Place_check.place = Point_map_place.player map.stand hit.camera; hit })
    hit

let readings ~maps seen = List.filter_map reading (paired maps seen)
let place ~maps seen = Place_check.judge (readings ~maps seen)
