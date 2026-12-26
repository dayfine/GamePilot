type points = Sv_nav.Recorded_path.point list

(* A point is kept to the nearest [cell], a wall's points becoming one a cell,
   while within [kept]; [most] in all. *)
type memory = { cell : float; kept : float; most : int }

let memory = { cell = 0.25; kept = 2.5; most = 120 }
let in_cell v = Float.round (v /. memory.cell) *. memory.cell

let add rocks ~walk:(x, y) seen =
  let placed = List.map (fun (a, c) -> (in_cell a, in_cell c)) seen in
  let near (a, c) = Float.hypot (a -. x) (c -. y) <= memory.kept in
  let all = List.sort_uniq compare (placed @ List.filter near rocks) in
  List.filteri (fun i _ -> i < memory.most) all

(* Ground does not move or see: less room and a shorter look ahead than for a
   Pokémon. *)
type ground_room = { need : float; horizon : float }

let ground_room = { need = 0.2; horizon = 1.5 }

let margin rocks ~walk:(x, y) ~heading =
  let a = Overworld_camera.radians heading in
  let da = cos a and dc = sin a in
  let room (along, across) =
    let ra = along -. x and rc = across -. y in
    let at =
      Float.max 0. (Float.min ground_room.horizon ((ra *. da) +. (rc *. dc)))
    in
    Float.hypot (ra -. (da *. at)) (rc -. (dc *. at)) -. ground_room.need
  in
  List.fold_left (fun least r -> Float.min least (room r)) Float.infinity rocks
