type t = Switch_home | Switch_home_no_save of string | In_game | Any
type endpoints = { starts_on : t; leaves : t }

let to_string = function
  | Switch_home -> "Switch HOME"
  | Switch_home_no_save g -> Printf.sprintf "Switch HOME (no %s save)" g
  | In_game -> "in game"
  | Any -> "any"

let fits ~after ~before =
  match (after, before) with
  | _, Any -> true
  | Switch_home_no_save _, Switch_home -> true
  | a, b -> a = b

let mismatch ~after ~before =
  if fits ~after ~before then None
  else
    Some
      (Printf.sprintf "previous step leaves %s, next step starts on %s"
         (to_string after) (to_string before))
