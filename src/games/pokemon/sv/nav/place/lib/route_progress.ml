module Route = Sv_rules.Goal_route

type t = {
  from : Route.point;
  behind : Route.point list;  (** the last passed first *)
  left : Route.point list;
}

let start ~from places = { from; behind = []; left = places }
let left t = t.left
let behind t = List.length t.behind
let last_behind t = match t.behind with at :: _ -> Some at | [] -> None
let point (p : Sv_motion.Goal_walk.pose) : Route.point = { x = p.x; y = p.y }

(* The way from one point to another: its length, and as a direction. *)
type way = { far : float; x : float; y : float }

let way (a : Route.point) (b : Route.point) =
  let far = Route.distance a b in
  let part d = if far > 0. then d /. far else 0. in
  { far; x = part (b.x -. a.x); y = part (b.y -. a.y) }

(* Two directions this far apart, 120 degrees, add up to one of length 1. Past
   that the middle one lies so far from both that a place is passed too early. *)
let shortest_middle = 1.

(* How far past [at] the player is, square to its line. *)
let past ~before ~next (at : Route.point) (player : Route.point) =
  let on = way at next in
  let through =
    match before with
    | None -> on
    | Some before ->
        let there = way before at in
        let middle =
          way { x = 0.; y = 0. } { x = there.x +. on.x; y = there.y +. on.y }
        in
        if middle.far < shortest_middle then there else middle
  in
  ((player.x -. at.x) *. through.x) +. ((player.y -. at.y) *. through.y)

(* A place this little ahead is as good as passed: turning to it takes the
   player off the way. *)
let nearly = 0.5

let rec moved t pose =
  match t.left with
  | at :: (next :: _ as rest)
    when past ~before:(last_behind t) ~next at (point pose) >= -.nearly ->
      moved { t with behind = at :: t.behind; left = rest } pose
  | _ -> t

let set_back t pose =
  match t.behind with
  | at :: behind -> moved { t with behind; left = at :: t.left } pose
  | [] -> moved t pose

type near_end = { apart : float; along : float }

let near_end = { apart = 2.; along = 1. }

(* From further than this to the side of the last place, straight on may be the
   wall beside a door. A walk that already runs on is turned back from [beside]
   only. *)
let in_line = 0.5
let beside = 1.

(* Less far past it may be a player held up by a wall. *)
let well_past ~ahead = ahead <= -.nearly

(* Where the way to the next place begins. *)
let last_left t = Option.value (last_behind t) ~default:t.from

(* How far the last place is still ahead, along the way to it, and to a side. *)
let ahead_and_aside t pose last =
  let there = way (last_left t) last and left = way (point pose) last in
  let part a b = left.far *. ((left.x *. a) +. (left.y *. b)) in
  (part there.x there.y, Float.abs (part there.y (-.there.x)))

let at_end t pose =
  match t.left with
  | [ last ] ->
      let ahead, aside = ahead_and_aside t pose last in
      Route.distance (point pose) last < near_end.apart
      && ahead < near_end.along
      && (well_past ~ahead || aside < in_line)
  | _ -> false

let to_go t pose =
  match t.left with
  | [ last ] ->
      let ahead, aside = ahead_and_aside t pose last in
      ahead >= near_end.along || aside >= near_end.apart
      || ((not (well_past ~ahead)) && aside >= beside)
  | left -> left <> []

let rec last_way = function
  | [ a; b ] -> Some (Route.bearing a b)
  | _ :: rest -> last_way rest
  | [] -> None

let end_heading t =
  match t.left with [] -> None | left -> last_way (last_left t :: left)

(* Nearer, a small error of place is a large one of heading. *)
let at_feet = 1.5

let rec direction t pose =
  match t.left with
  | [] -> None
  | [ last ] -> Some (Route.bearing (point pose) last)
  | next :: _ when Route.distance (point pose) next >= at_feet ->
      Some (Route.bearing (point pose) next)
  | _ :: rest -> direction { t with left = rest } pose
