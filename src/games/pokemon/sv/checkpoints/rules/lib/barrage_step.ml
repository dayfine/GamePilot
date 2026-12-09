type t = Hold of int | Face of float | Lets_go | Wait of int

let to_string = function
  | Hold ms -> Printf.sprintf "hold %d" ms
  | Face deg -> Printf.sprintf "face %.1f" deg
  | Lets_go -> "lets_go"
  | Wait ms -> Printf.sprintf "wait %d" ms
