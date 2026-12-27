module Walk = Sv_rules.Walk_args
module Motion = Sv_motion.Motion
module Moves = Sv_motion.Stick_moves

let turned motion moves =
  let ms = float_of_int (Moves.total_ms moves) in
  Motion.turned motion moves { from_ms = 0.; until_ms = ms }

let straight (m : Walk.stick_move) = { m with right_stick = (0., 0.) }

(* The first [ms] of a move without its bend. *)
let split (m : Walk.stick_move) ~ms =
  List.map straight (Moves.first ~hold_ms:ms [ m ])
  @ Moves.last ~hold_ms:(m.hold_ms - ms) [ m ]

let rec without motion ~deg = function
  | [] -> []
  | (m : Walk.stick_move) :: rest ->
      let bend = turned motion [ m ] in
      let share =
        if bend = 0. then 0. else Float.max 0. (Float.min 1. (deg /. bend))
      in
      let ms = Float.(to_int (round (share *. of_int m.hold_ms))) in
      split m ~ms @ without motion ~deg:(deg -. (share *. bend)) rest
