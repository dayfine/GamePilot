(* Held in milliseconds. *)
type t = float

let per_second = 1000.
let of_ms ms = ms
let in_ms t = t
let of_whole_ms = float_of_int
let of_seconds s = s *. per_second
let in_seconds t = t /. per_second
let ( + ) = ( +. )
let ( - ) = ( -. )
