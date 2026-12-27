type pose = { x : float; y : float; heading : float }
type point = { x : float; y : float }
type hazard_kind = Rock | Drop | Wall
type hazard = { id : string; kind : hazard_kind; points : point list }

let half_turn = 180.
let distance a b = Float.hypot (b.x -. a.x) (b.y -. a.y)
let bearing a b = Float.atan2 (b.x -. a.x) (b.y -. a.y) *. half_turn /. Float.pi

let further (p : point) ~heading ~by : point =
  let angle = heading *. Float.pi /. half_turn in
  { x = p.x +. (by *. sin angle); y = p.y +. (by *. cos angle) }

let wrap d =
  let r = Float.rem d (2. *. half_turn) in
  if r > half_turn then r -. (2. *. half_turn)
  else if r <= -.half_turn then r +. (2. *. half_turn)
  else r
