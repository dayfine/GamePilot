type points = Sv_motion.Recorded_path.point list

(* [horizon]: how much of a way is judged. *)
type ground_room = { need : float; horizon : float }

let ground_room = { need = 0.2; horizon = 1.5 }

(* A way that touches is refused: less room than any Pokémon leaves (-0.85). *)
let touching = -2.
let step = 0.1
let least = List.fold_left Float.min Float.infinity

let gap points (x, y) =
  least (List.map (fun (a, c) -> Float.hypot (a -. x) (c -. y)) points)

let room_of gap =
  gap -. ground_room.need +. if gap < Free_way.body then touching else 0.

let at points place = room_of (gap points place)

let along ?(horizon = ground_room.horizon) points way =
  let steps = int_of_float (Float.round (horizon /. step)) in
  let here = way 0.
  and later = List.init steps (fun i -> way (step *. float_of_int (i + 1))) in
  let least_gap point =
    let later = least (List.map (gap [ point ]) later) in
    if later >= gap [ point ] here then Float.infinity else later
  in
  room_of (least (List.map least_gap points))
