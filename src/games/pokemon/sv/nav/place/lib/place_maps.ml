type map = { name : string; stand : Point_map_place.stand }

let maps_read = 3

let nearest maps place =
  let off map = Place_check.apart map.stand.player place in
  List.sort (fun a b -> Float.compare (off a) (off b)) maps
  |> List.filteri (fun i _ -> i < maps_read)

(* Seconds of running: a player held by companions was 2 to 4 behind the
   count. *)
let widen_by = 2.5
let sides = 2

(* Behind first: what holds the player leaves the count ahead. *)
let after_misses maps (place : Sv_motion.Goal_walk.pose) ~course ~misses =
  let near = nearest maps place in
  if misses <= 0 then near
  else
    let by = if misses mod sides = 1 then -.widen_by else widen_by in
    let there =
      Sv_rules.Goal_route.further
        { x = place.x; y = place.y }
        ~heading:course ~by
    in
    let others = List.filter (fun map -> not (List.memq map near)) maps in
    near @ nearest others { place with x = there.x; y = there.y }

(* Seconds of running. *)
let count_holds_within = 1.
let near_the_count due place = Place_check.apart due place <= count_holds_within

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
let tilt ~maps seen = Place_check.tilt (readings ~maps seen)
let place ~maps seen = Place_check.judge (readings ~maps seen)
