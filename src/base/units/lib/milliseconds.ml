type t = float

let per_second = 1000.
let of_float ms = ms
let of_int = float_of_int
let of_seconds s = s *. per_second
let in_seconds ms = ms /. per_second
let ( + ) = ( +. )
let ( - ) = ( -. )
