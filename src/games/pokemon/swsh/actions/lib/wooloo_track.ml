module Flock = Swsh_readers.Wooloo_flock
module Push = Wooloo_push

type move = { from : Push.point; onto : Push.point }

let max_match_px = 200.
let still_px = 15.
let centre (b : Flock.blob) : Push.point = { x = b.x; y = b.y }

let distance (a : Push.point) (b : Push.point) =
  Float.hypot (a.x -. b.x) (a.y -. b.y)

let pairs ~before ~after =
  List.concat_map
    (fun (i, a) ->
      List.filter_map
        (fun (j, b) ->
          let d = distance (centre a) (centre b) in
          if d <= max_match_px then Some (d, i, j) else None)
        after)
    before
  |> List.sort compare

let indexed l = List.mapi (fun i b -> (i, b)) l

let matches ~before ~after =
  let before = indexed before and after = indexed after in
  let take (used_b, used_a, moves) (_, i, j) =
    if List.mem i used_b || List.mem j used_a then (used_b, used_a, moves)
    else
      let from = centre (List.assoc i before) in
      let onto = centre (List.assoc j after) in
      (i :: used_b, j :: used_a, { from; onto } :: moves)
  in
  let _, _, moves = List.fold_left take ([], [], []) (pairs ~before ~after) in
  List.rev moves

(* A move along one axis less than this share of the other is straight. *)
let straight_share = 0.4

let direction m =
  let dx = m.onto.x -. m.from.x and dy = m.onto.y -. m.from.y in
  if Float.hypot dx dy < still_px then "still"
  else
    let ns =
      if Float.abs dy < straight_share *. Float.abs dx then ""
      else if dy < 0. then "N"
      else "S"
    in
    let ew =
      if Float.abs dx < straight_share *. Float.abs dy then ""
      else if dx > 0. then "E"
      else "W"
    in
    ns ^ ew

let describe_move m =
  match direction m with
  | "still" -> Printf.sprintf "(%.0f, %.0f) still" m.from.x m.from.y
  | dir ->
      Printf.sprintf "(%.0f, %.0f) %s %.0f px" m.from.x m.from.y dir
        (distance m.from m.onto)

let describe ~before ~after =
  let moves = matches ~before ~after in
  let n = List.length moves in
  Printf.sprintf "%s; %d new, %d gone"
    (if moves = [] then "none tracked"
     else String.concat ", " (List.map describe_move moves))
    (List.length after - n)
    (List.length before - n)
