module Walk = Sv_rules.Walk_args
module Motion = Sv_motion.Motion

let turned motion moves =
  let ms = float_of_int (Sv_motion.Stick_moves.total_ms moves) in
  Motion.turned motion moves { from_ms = 0.; until_ms = ms }

let straight (m : Walk.stick_move) = { m with right_stick = (0., 0.) }

(* The first [ms] of a move without its bend. *)
let split (m : Walk.stick_move) ~ms =
  if ms <= 0 then [ m ]
  else if ms >= m.hold_ms then [ straight m ]
  else
    [ { (straight m) with hold_ms = ms }; { m with hold_ms = m.hold_ms - ms } ]

let rec without motion ~deg = function
  | [] -> []
  | (m : Walk.stick_move) :: rest ->
      let bend = turned motion [ m ] in
      let share = if bend = 0. then 0. else deg /. bend in
      let ms = Float.(round (min 1. (max 0. share) *. of_int m.hold_ms)) in
      let gone = if share <= 0. then 0. else Float.min 1. share *. bend in
      split m ~ms:(int_of_float ms) @ without motion ~deg:(deg -. gone) rest
