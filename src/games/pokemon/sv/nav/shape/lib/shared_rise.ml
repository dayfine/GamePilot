let ring = 0.15
let rings = 34
let way_width = 5.
let widest = 60.
let least_ways = 8
let low_share = 0.2
let steepest = 0.6

module Ways = Map.Make (Int)

let ring_of (p : Ground_points.point) =
  int_of_float (Float.hypot p.right p.ahead /. ring)

let by_ring points =
  let ways = Array.make rings Ways.empty in
  List.iter
    (fun (p : Ground_points.point) ->
      let turn = Space.degrees (Float.atan2 p.right p.ahead)
      and i = ring_of p in
      if Float.abs turn < widest && i < rings then
        let way = int_of_float (Float.floor (turn /. way_width)) in
        ways.(i) <- Ways.add_to_list way p.rise ways.(i))
    points;
  Array.to_list ways

let shared ways =
  if Ways.cardinal ways < least_ways then None
  else
    Ways.bindings ways
    |> List.filter_map (fun (_, rises) -> Middle_value.at_share low_share rises)
    |> Middle_value.median

(* No more than a player could have run up from the ring before. *)
let run_up before ways =
  let most = before +. (steepest *. ring) in
  match shared ways with
  | None -> before
  | Some rise -> Float.max 0. (Float.min most rise)

let taken_out points =
  let _, rises =
    List.fold_left_map
      (fun before ways ->
        let rise = run_up before ways in
        (rise, rise))
      0. (by_ring points)
  in
  let rises = Array.of_list rises in
  List.map
    (fun (p : Ground_points.point) ->
      { p with rise = p.rise -. rises.(min (ring_of p) (rings - 1)) })
    points
