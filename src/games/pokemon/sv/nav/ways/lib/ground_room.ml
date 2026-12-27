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

(* No way fits between two points this far apart. *)
let outline_every = 0.1

let outline ground =
  let along ((a, b) : side) =
    let parts =
      Float.ceil (Route.distance a b /. outline_every) |> Float.to_int
    in
    let at i =
      let k = float_of_int i /. float_of_int (max 1 parts) in
      (a.y +. (k *. (b.y -. a.y)), a.x +. (k *. (b.x -. a.x)))
    in
    List.init (parts + 1) at
  in
  List.concat_map (fun o -> List.concat_map along o.sides) ground

let drops = List.filter (fun o -> o.kind = Route.Drop)
let rocks = List.filter (fun o -> o.kind <> Route.Drop)

(* Which side of the line through a and b, by its sign. *)
let side_of ((a, b) : side) (p : Route.point) =
  ((b.x -. a.x) *. (p.y -. a.y)) -. ((b.y -. a.y) *. (p.x -. a.x))

(* From off the line to it or past it, between its ends. *)
let meets from upto ((a, b) as line) =
  let before = side_of line from in
  before <> 0.
  && before *. side_of line upto <= 0.
  && side_of (from, upto) a > 0. <> (side_of (from, upto) b > 0.)

let crosses ground from upto =
  List.exists
    (fun { kind; sides; _ } ->
      kind <> Route.Rock && List.exists (meets from upto) sides)
    ground

let rec crosses_along ground = function
  | a :: (b :: _ as rest) -> crosses ground a b || crosses_along ground rest
  | [ _ ] | [] -> false

type look = { every_ms : int; for_ms : int }

let looked_along = { every_ms = 50; for_ms = 6_000 }

(* A player who stands against a rock: so deep inside an outline is a wrong
   place; so soon they must be off it; so much nearer is as near. *)
type stuck = { deepest : float; free_within_ms : int; as_near : float }

let stuck = { deepest = 0.4; free_within_ms = 1_000; as_near = 0.02 }

(* The places with their rooms from the first free one on, how many come before
   it, and the least room of those. *)
let rec free ?(n = 0) ?(least = infinity) = function
  | (_, room) :: _ as rest when room >= touches -> Some (n, least, rest)
  | (_, room) :: rest -> free ~n:(n + 1) ~least:(Float.min least room) rest
  | [] -> None

let gets_free ground (start, first) (n, least, rest) =
  n * looked_along.every_ms <= stuck.free_within_ms
  && least >= first -. stuck.as_near
  && match rest with (p, _) :: _ -> not (crosses ground start p) | [] -> true

let without_the_start ground = function
  | ((_, room) as first) :: _ as way
    when room > -.stuck.deepest && room < touches -> (
      match free way with
      | Some ((_, _, rest) as found) when gets_free ground first found -> rest
      | Some _ | None -> way)
  | way -> way

let along ground places =
  if is_open ground then infinity
  else
    List.map (fun p -> (p, at ground p)) places
    |> without_the_start ground
    |> List.fold_left (fun least (_, room) -> Float.min least room) infinity

let places_on_a_ring = 8

let ring far =
  let step = 2. *. Float.pi /. float_of_int places_on_a_ring in
  let place k =
    let angle = step *. float_of_int k in
    (far *. sin angle, far *. cos angle)
  in
  if far = 0. then [ (0., 0.) ] else List.init places_on_a_ring place

let from_around ground ~rings places =
  let room (right, ahead) =
    let moved (p : Route.point) : Route.point =
      { x = p.x +. right; y = p.y +. ahead }
    in
    match List.map (fun p -> at ground (moved p)) places with
    | first :: _ when first <= 0. -> None
    | rooms -> Some (List.fold_left Float.min infinity rooms)
  in
  List.filter_map room (List.concat_map ring rings)
