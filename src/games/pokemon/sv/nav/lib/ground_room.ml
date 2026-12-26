module Route = Sv_rules.Goal_route

type side = Route.point * Route.point

(* What stops the player, and the box round it: most are too far off to look at
   closely. *)
type obstacle = {
  kind : Route.hazard_kind;
  sides : side list;
  low : Route.point;
  high : Route.point;
}

type ground = obstacle list

let open_ground = []
let is_open ground = ground = []
let touches = 0.1

(* A drop's line is as drawn from pictures: it is taken to lie this much nearer.
   *)
let drop_nearer = 0.05

let off_side (p : Route.point) ((a, b) : Route.point * Route.point) =
  let dx = b.x -. a.x and dy = b.y -. a.y in
  let square = (dx *. dx) +. (dy *. dy) in
  let along = ((p.x -. a.x) *. dx) +. ((p.y -. a.y) *. dy) in
  let k =
    if square > 0. then Float.max 0. (Float.min 1. (along /. square)) else 0.
  in
  Route.distance p { x = a.x +. (k *. dx); y = a.y +. (k *. dy) }

let rec sides = function
  | a :: (b :: _ as rest) -> (a, b) :: sides rest
  | [ _ ] | [] -> []

let closed = function [] -> [] | first :: _ as points -> points @ [ first ]

(* A line from the point to the left crosses the outline an odd number of times.
   *)
let inside (p : Route.point) sides =
  let crosses ((a, b) : Route.point * Route.point) =
    a.y > p.y <> (b.y > p.y)
    && p.x < a.x +. ((p.y -. a.y) *. (b.x -. a.x) /. (b.y -. a.y))
  in
  List.length (List.filter crosses sides) mod 2 = 1

let known hazards =
  let obstacle (h : Route.hazard) =
    let points = if h.kind = Rock then closed h.points else h.points in
    let most pick within from =
      List.fold_left (fun v p -> within v (pick p)) from points
    in
    let x (p : Route.point) = p.x and y (p : Route.point) = p.y in
    let corner within from : Route.point =
      { x = most x within from; y = most y within from }
    in
    {
      kind = h.kind;
      sides = sides points;
      low = corner Float.min infinity;
      high = corner Float.max neg_infinity;
    }
  in
  List.map obstacle hazards

let off_box (p : Route.point) { low; high; _ } =
  let beyond v low high = Float.max 0. (Float.max (low -. v) (v -. high)) in
  Float.hypot (beyond p.x low.x high.x) (beyond p.y low.y high.y)

let off (p : Route.point) { kind; sides; _ } =
  let nearest =
    List.fold_left
      (fun least s -> Float.min least (off_side p s))
      infinity sides
  in
  match kind with
  | Wall -> nearest
  | Drop -> nearest -. drop_nearer
  | Rock -> if inside p sides then -.nearest else nearest

let at ground p =
  List.fold_left
    (fun least o ->
      if off_box p o -. drop_nearer >= least then least
      else Float.min least (off p o))
    infinity ground

let drops = List.filter (fun o -> o.kind = Route.Drop)
let rocks = List.filter (fun o -> o.kind <> Route.Drop)

type judged = { for_ms : int; every_ms : int }

let judged = { for_ms = 6_000; every_ms = 50 }

let places ~before pose moves =
  let { for_ms; every_ms } = judged in
  Stick_motion.along ~before ~every_ms ~for_ms pose moves
  |> List.map (fun (p : Goal_walk.pose) : Route.point -> { x = p.x; y = p.y })

(* A player who stands against a rock: so deep inside an outline is a wrong
   place; so soon they must be off it; so much nearer is as near. *)
type stuck = { deepest : float; free_within_ms : int; as_near : float }

let stuck = { deepest = 0.4; free_within_ms = 1_000; as_near = 0.02 }

(* The rooms from the first free one on, how many come before it, and the least
   of those. *)
let rec free ?(n = 0) ?(least = infinity) = function
  | room :: _ as rest when room >= touches -> Some (n, least, rest)
  | room :: rest -> free ~n:(n + 1) ~least:(Float.min least room) rest
  | [] -> None

let gets_free ~first (n, least, _) =
  n * judged.every_ms <= stuck.free_within_ms && least >= first -. stuck.as_near

let without_the_start = function
  | first :: _ as rooms when first > -.stuck.deepest && first < touches ->
      Option.bind (free rooms) (fun found ->
          let _, _, rest = found in
          if gets_free ~first found then Some rest else None)
      |> Option.value ~default:rooms
  | rooms -> rooms

let along ground ~before pose moves =
  if is_open ground then infinity
  else
    places ~before pose moves
    |> List.map (at ground)
    |> without_the_start
    |> List.fold_left Float.min infinity

let places_on_a_ring = 8

let ring far =
  let step = 2. *. Float.pi /. float_of_int places_on_a_ring in
  let place k =
    let angle = step *. float_of_int k in
    (far *. sin angle, far *. cos angle)
  in
  if far = 0. then [ (0., 0.) ] else List.init places_on_a_ring place

let from_around ground ~before ~rings pose moves =
  let way = places ~before pose moves in
  let room (right, ahead) =
    let moved (p : Route.point) : Route.point =
      { x = p.x +. right; y = p.y +. ahead }
    in
    match List.map (fun p -> at ground (moved p)) way with
    | first :: _ when first <= 0. -> None
    | rooms -> Some (List.fold_left Float.min infinity rooms)
  in
  List.filter_map room (List.concat_map ring rings)
