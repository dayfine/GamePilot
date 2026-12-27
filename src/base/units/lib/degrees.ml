type t = float

let of_float deg = deg
let half_turn = 180.
let full_turn = 360.

let turn ~from ~to_ =
  let t = Float.rem (to_ -. from) full_turn in
  if t > half_turn then t -. full_turn
  else if t <= -.half_turn then t +. full_turn
  else t

let apart a b = Float.abs (turn ~from:a ~to_:b)
