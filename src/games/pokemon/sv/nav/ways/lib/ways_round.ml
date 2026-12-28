module Route = Sv_rules.Goal_route

type look = {
  places : int;  (** a way may leave out near places, and join at a later one *)
  within : float;  (** that far from the player *)
}

let joins = { places = 3; within = 9. }
let cell_s = 0.2

(* Of the grid, round the player and the places looked at: the second when the
   first has no way. *)
type margins = { small : float; large : float }

let margins = { small = 3.; large = 9. }

type cost = {
  room : float;  (** kept where it can be *)
  close : float;  (** of a cell without any, beside 1 for a free one *)
  on_line : float;  (** so far from the route's line costs nothing *)
  off_line : float;  (** a second further off *)
  furthest : float;  (** counted no further than that *)
}

let cost =
  { room = 0.7; close = 4.; on_line = 0.8; off_line = 2.; furthest = 3. }

(* Closer than this no way leads, but the first second may from beside a rock, if
   it comes no nearer, and from beside a wall or a drop, if it stays on this
   side. *)
let clear = 0.1
let least_room = Ground_room.touches +. clear

(* But the route's own line leads through a gap between rocks or walls that it was
   laid through: a cell this near to it, as one is to every place on it, needs
   only be free of them. Its room to a drop stays. *)
let by_line = cell_s /. Float.sqrt 2.

let laid_through ~to_line ~room ~drop =
  to_line <= by_line && room > 0. && drop >= least_room

let feet = 1.
let deepest = -0.4

type grid = {
  here : Route.point;
  crosses : Route.point -> Route.point -> bool;
      (** the way between crosses a wall or a drop *)
  low : Route.point;
  columns : int;
  rows : int;
  costs : float Lazy.t array;
      (** for each second run; [infinity] where none is. The search looks at few
          of the cells *)
}

let clip least most v = Float.max least (Float.min most v)

let cell_cost ground ~line ~off_drops (here : Route.point) =
  let drops = Ground_room.drops ground in
  let own = Ground_room.at ground here
  and own_drop = Ground_room.at drops here in
  let as_near room own = room > own -. (cell_s /. 2.) in
  let line =
    Ground_room.known [ { id = "line"; kind = Wall; points = line } ]
  in
  fun (p : Route.point) ->
    let room = Ground_room.at ground p and drop = Ground_room.at drops p in
    let by_feet = Route.distance p here < feet
    and to_line = Ground_room.at line p in
    let stops =
      room < least_room
      && (not (laid_through ~to_line ~room ~drop))
      && not (by_feet && as_near room own && own > deepest)
    and falls = drop < off_drops && not (by_feet && as_near drop own_drop) in
    if stops || falls then infinity
    else
      let close = clip 0. cost.room (cost.room -. room) /. cost.room in
      let off = to_line -. cost.on_line in
      1. +. (cost.close *. close) +. (cost.off_line *. clip 0. cost.furthest off)

let point_of grid k : Route.point =
  {
    x = grid.low.x +. (cell_s *. float_of_int (k mod grid.columns));
    y = grid.low.y +. (cell_s *. float_of_int (k / grid.columns));
  }

let make ground cost_at ~margin here others =
  let spots = here :: others in
  let bound pick within = List.fold_left within (pick (List.hd spots)) in
  let of_all pick within = bound pick within (List.map pick spots) in
  let x (p : Route.point) = p.x and y (p : Route.point) = p.y in
  let low : Route.point =
    { x = of_all x Float.min -. margin; y = of_all y Float.min -. margin }
  in
  let cells high low =
    Float.to_int (Float.ceil ((high +. margin -. low) /. cell_s)) + 1
  in
  let columns = cells (of_all x Float.max) low.x
  and rows = cells (of_all y Float.max) low.y in
  let grid =
    {
      here;
      crosses = Ground_room.crosses ground;
      low;
      columns;
      rows;
      costs = [||];
    }
  in
  let cost k = lazy (cost_at (point_of grid k)) in
  { grid with costs = Array.init (columns * rows) cost }

let cost grid k = Lazy.force grid.costs.(k)

let cell_of grid (p : Route.point) =
  let along v low = Float.to_int (Float.round ((v -. low) /. cell_s)) in
  (along p.y grid.low.y * grid.columns) + along p.x grid.low.x

(* The player stands in this cell, so a way may begin in it, however near its
   middle is to a rock. *)
let free_to_leave grid k =
  if cost grid k = infinity then grid.costs.(k) <- lazy 1.

(* What the straight leg costs. *)
let leg_cost grid (a : Route.point) (b : Route.point) =
  let far = Route.distance a b in
  let n = max 1 (Float.to_int (Float.ceil (far /. (cell_s /. 2.)))) in
  let at k =
    let part = float_of_int k /. float_of_int n in
    let on a b = a +. (part *. (b -. a)) in
    cost grid (cell_of grid { x = on a.x b.x; y = on a.y b.y })
  in
  let rec sum k total =
    if k > n || total = infinity then total else sum (k + 1) (total +. at k)
  in
  if grid.crosses a b then infinity else far *. sum 0 0. /. float_of_int (n + 1)

let around =
  let one = [ -1; 0; 1 ] in
  List.concat_map (fun i -> List.map (fun j -> (i, j)) one) one
  |> List.filter (fun step -> step <> (0, 0))

let neighbours grid k =
  let column = k mod grid.columns and row = k / grid.columns in
  let step (i, j) =
    let x = column + i and y = row + j in
    let half = cell_s *. Float.hypot (float_of_int i) (float_of_int j) /. 2. in
    if x >= 0 && x < grid.columns && y >= 0 && y < grid.rows then
      Some ((y * grid.columns) + x, half)
    else None
  in
  List.filter_map step around

module Nearest = Set.Make (struct
  type t = float * int

  let compare (a, i) (b, j) =
    match Float.compare a b with 0 -> Int.compare i j | order -> order
end)

type search = {
  far : float array;  (** what it costs to get there *)
  came : int array;
}

(* Only by the player's feet are cells free on both sides of a line, so near to
   it. *)
let steps_over grid ~start from k =
  let place k = if k = start then grid.here else point_of grid k in
  Route.distance (place k) grid.here < feet +. cell_s
  && grid.crosses (place from) (place k)

(* On to a neighbour, if no cheaper way there is known. *)
let reach grid ~start { far; came } from next (k, half) =
  let costs = half *. (cost grid from +. cost grid k) in
  let there = far.(from) +. costs in
  if there < far.(k) && not (steps_over grid ~start from k) then (
    far.(k) <- there;
    came.(k) <- from;
    Nearest.add (there, k) next)
  else next

(* The cheapest ways from a cell to these others. *)
let search grid start goals =
  let cells = Array.length grid.costs in
  let found =
    { far = Array.make cells infinity; came = Array.make cells start }
  in
  let on k next =
    List.fold_left (reach grid ~start found k) next (neighbours grid k)
  in
  let rec go goals next =
    match (goals, Nearest.min_elt_opt next) with
    | [], _ | _, None -> ()
    | _, Some ((d, k) as nearest) ->
        let next = Nearest.remove nearest next in
        if d > found.far.(k) then go goals next
        else go (List.filter (( <> ) k) goals) (on k next)
  in
  found.far.(start) <- 0.;
  go goals (Nearest.singleton (0., start));
  found

let cells_to { came; _ } ~start k =
  let rec back way k =
    if k = start then k :: way else back (k :: way) came.(k)
  in
  back [] k

(* Each more leg costs this. *)
let a_leg = 0.4

type cheapest = { costs : float; way : Route.point list  (** the last first *) }

(* The fewest legs that cost little more than the way itself; without its first
   place. A second costs 1 at least, so most legs need no closer look. *)
let pulled_tight grid first rest =
  let onto p best from =
    match from.way with
    | last :: _ when from.costs +. Route.distance last p +. a_leg < best.costs
      ->
        let costs = from.costs +. leg_cost grid last p +. a_leg in
        if costs < best.costs then { costs; way = p :: from.way } else best
    | _ -> best
  in
  let add ways p =
    List.fold_left (onto p) { costs = infinity; way = [] } ways :: ways
  in
  match List.fold_left add [ { costs = 0.; way = [ first ] } ] rest with
  | { way = _ :: _ as way; _ } :: _ -> List.tl (List.rev way)
  | _ -> []

let rec length = function
  | a :: (b :: _ as rest) -> Route.distance a b +. length rest
  | [ _ ] | [] -> 0.

(* The places to join at, each with those after it. *)
let goals here places =
  let rec go n = function
    | goal :: rest when n < joins.places ->
        let near = n = 0 || Route.distance here goal <= joins.within in
        if near then (goal, rest) :: go (n + 1) rest else go (n + 1) rest
    | _ -> []
  in
  go 0 places

let from ground ~line ~off_drops here places =
  let goals = goals here places in
  let cost_at = cell_cost ground ~line ~off_drops here in
  let found margin =
    let grid = make ground cost_at ~margin here (List.map fst goals) in
    let start = cell_of grid here in
    free_to_leave grid start;
    let found =
      search grid start (List.map (fun (goal, _) -> cell_of grid goal) goals)
    in
    let way (goal, rest) =
      let k = cell_of grid goal in
      let costs = found.far.(k) +. length (goal :: rest) in
      let between =
        match cells_to found ~start k with
        | _ :: cells -> List.filter (( <> ) k) cells |> List.map (point_of grid)
        | [] -> []
      in
      let tight =
        match pulled_tight grid here (between @ [ goal ]) with
        | [] -> between @ [ goal ]
        | legs -> legs
      in
      let way = tight @ rest in
      if
        Float.is_finite costs
        && not (Ground_room.crosses_along ground (here :: way))
      then Some (costs, way)
      else None
    in
    List.filter_map way goals
  in
  let ways =
    match found margins.small with [] -> found margins.large | ways -> ways
  in
  List.stable_sort (fun (a, _) (b, _) -> Float.compare a b) ways |> List.map snd
