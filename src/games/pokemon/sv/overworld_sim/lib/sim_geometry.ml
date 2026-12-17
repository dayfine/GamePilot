type vec = { x : float; y : float }

let half_turn = 180.
let radians deg = deg *. Float.pi /. half_turn
let degrees rad = rad *. half_turn /. Float.pi
let dir heading = { x = sin (radians heading); y = cos (radians heading) }
let add a b = { x = a.x +. b.x; y = a.y +. b.y }
let sub a b = { x = a.x -. b.x; y = a.y -. b.y }
let scale k a = { x = k *. a.x; y = k *. a.y }
let dot a b = (a.x *. b.x) +. (a.y *. b.y)
let norm a = Float.hypot a.x a.y
let heading_of v = degrees (Float.atan2 v.x v.y)
let distance a b = norm (sub a b)
let quarter_turn = half_turn /. 2.

(* The heading a quarter turn right of [heading]. *)
let right_of heading = heading +. quarter_turn

(* Whether segments a-b and c-d cross. *)
let crosses a b c d =
  let side p q r =
    ((q.x -. p.x) *. (r.y -. p.y)) -. ((q.y -. p.y) *. (r.x -. p.x))
  in
  let d1 = side c d a and d2 = side c d b in
  let d3 = side a b c and d4 = side a b d in
  d1 *. d2 < 0. && d3 *. d4 < 0.

let rec edges = function
  | a :: (b :: _ as rest) -> (a, b) :: edges rest
  | _ -> []

let crosses_line a b points =
  List.exists (fun (c, d) -> crosses a b c d) (edges points)

(* Ray casting: a ring's first point is repeated as its last. *)
let inside p points =
  List.fold_left
    (fun odd (a, b) ->
      if
        a.y > p.y <> (b.y > p.y)
        && p.x < ((b.x -. a.x) *. (p.y -. a.y) /. (b.y -. a.y)) +. a.x
      then not odd
      else odd)
    false (edges points)
