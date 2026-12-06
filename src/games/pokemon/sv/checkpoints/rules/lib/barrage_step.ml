type t = Hold of int | Face of float | Lets_go

let to_string = function
  | Hold ms -> Printf.sprintf "hold %d" ms
  | Face deg -> Printf.sprintf "face %.1f" deg
  | Lets_go -> "lets_go"
