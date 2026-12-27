module Pokemon_dodge = Sv_avoid.Pokemon_dodge
module Ground = Sv_readers.Ground_ahead

(* A cell with this much not grass is not run through. *)
let blocked = 0.04
let mild = 30.
let hard = 60.

(* Closer to the line than this is on it. *)
let on_line_s = 0.3
let centre = Ground.columns / 2
let free row c = c >= 0 && c < Ground.columns && Array.get row c < blocked

(* The cells a path turned by [deg] runs through: straight on, the middle
   column; a mild turn leaves the near middle cell for the next far one; a hard
   turn runs through the two near cells on its side. *)
let clear (g : Ground.t) deg =
  let side = if deg > 0. then 1 else -1 in
  if deg = 0. then free g.near centre && free g.far centre
  else if Float.abs deg <= mild then
    free g.near centre && free g.far (centre + side)
  else free g.near (centre + side) && free g.near (centre + (2 * side))

let not_grass (g : Ground.t) side =
  let at row k = Array.get row (centre + (side * k)) in
  at g.near 1 +. at g.near 2 +. at g.far 1 +. at g.far 2

(* +1 when the right has more grass, -1 the left. *)
let grassier g = if not_grass g 1 <= not_grass g (-1) then 1. else -1.

let back t =
  let off = Sv_avoid.Line_place.off_line (Pokemon_dodge.line t) in
  if off > on_line_s then -.mild else if off < -.on_line_s then mild else 0.

(* The rim's rock this near beside the walk is too near. *)
let close = 0.25

(* The rim's rock this much in a cell: the rim is in sight there. *)
let in_sight = 0.10

(* Along a ledge's rim ([rim] +1 on the right, -1 on the left) the walk keeps
   the rim's rock one cell away: off it when it is under or beside the walk,
   toward it when it shows only far to its side, and straight on when no rock
   shows there at all, so a grass brow is never turned to. The grass seen past
   the rock is a drop: nothing is passed on the rim's side. *)
let hug ~rim (g : Ground.t) =
  let s = if rim > 0. then 1 else -1 in
  let n k = Array.get g.near (centre + (s * k)) in
  let f k = Array.get g.far (centre + (s * k)) in
  if n 0 >= blocked then -.rim *. hard
  else if n 1 >= close || f 0 >= blocked then -.rim *. mild
  else if
    n 1 < blocked
    && f 1 < blocked
    && n 2 < in_sight
    && (f 2 >= in_sight || n 2 >= blocked)
  then rim *. mild
  else 0.

(* A turn already held keeps its side while the way ahead is not clear: a walk
   that changes side at each frame goes nowhere. *)
let turn t ~rim ~held g =
  if rim <> 0. then hug ~rim g
  else if clear g 0. then
    let b = back t in
    if b <> 0. && clear g b then b else 0.
  else
    let side =
      if held > 0. then 1. else if held < 0. then -1. else grassier g
    in
    match
      List.find_opt (clear g)
        [ side *. mild; side *. hard; -.side *. mild; -.side *. hard ]
    with
    | Some deg -> deg
    | None -> side *. hard
