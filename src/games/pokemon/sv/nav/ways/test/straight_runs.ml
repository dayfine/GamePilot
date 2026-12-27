(* A made-up way to travel for the planners' tests: straight from point to
   point, and not able to turn on the run to a point nearer than 2. *)
module Path = Sv_ways.Planned_path
module Route = Sv_rules.Goal_route

let look = Sv_ways.Ground_room.looked_along
let circle = 2.
let step = float_of_int look.every_ms /. 1000.

let rec places (at : Route.point) = function
  | [] -> []
  | (point : Route.point) :: rest ->
      let far = Route.distance at point in
      if far < step then places at rest
      else
        let on a b = a +. ((b -. a) *. step /. far) in
        let next : Route.point = { x = on at.x point.x; y = on at.y point.y } in
        next :: places next (point :: rest)

let runs (path : Path.t) : Path.run option =
  let here : Route.point = { x = path.from.x; y = path.from.y } in
  let way = here :: places here path.points in
  let length_ms = List.length (List.tl way) * look.every_ms in
  let lasts_ms =
    match path.ending with
    | Last_point -> length_ms
    | After_ms ms -> min ms length_ms
  in
  let shown n = n * look.every_ms <= min look.for_ms lasts_ms in
  let near point = Route.distance here point < circle in
  match path with
  | { camera = Turns; points = first :: _; _ } when near first -> None
  | { points = []; _ } -> None
  | _ -> Some { places = List.filteri (fun n _ -> shown n) way; lasts_ms }
