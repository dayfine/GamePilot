module Ways = Sv_ground_shape.Ways_ahead
module Legs = Sv_rules.Route_legs

type t = { near : Way_shown.near option; camera : float  (** the last one *) }

let start = { near = None; camera = 0. }

(* Between straight ahead and square to the side. *)
let nearest_deg = 30.
let furthest_deg = 60.
let least_ways = 3

(* In seconds of running: further than the first turn away from a rock goes. *)
let open_s = 2.

(* A player held up sees no ground move. *)
let recent_ms = 4_000.

let look t (look : Way_shown.t) =
  let is_seen (w : Ways.way) = w.found <> Unseen in
  let near =
    match look.near with
    | Some near when List.exists is_seen near.ways -> look.near
    | Some _ | None -> t.near
  in
  { near; camera = look.camera }

let is_open (near : Way_shown.near) ~camera side =
  let toward (w : Ways.way) =
    let right = Sv_rules.Goal_route.wrap (near.camera +. w.turn -. camera) in
    match side with Legs.Left -> -.right | Right -> right
  in
  let goes_on (w : Ways.way) =
    toward w >= nearest_deg
    && toward w <= furthest_deg
    && w.found <> Unseen && w.at >= open_s
  in
  List.length (List.filter goes_on near.ways) >= least_ways

let without t ~at_ms (beside : Legs.beside) : Legs.beside =
  match t.near with
  | Some near when at_ms -. near.at_ms <= recent_ms ->
      let kept side what =
        if what = Some Legs.Wall && is_open near ~camera:t.camera side then None
        else what
      in
      { left = kept Left beside.left; right = kept Right beside.right }
  | Some _ | None -> beside
