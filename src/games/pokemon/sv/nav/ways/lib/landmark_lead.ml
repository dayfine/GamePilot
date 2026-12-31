let wrap = Sv_rules.Goal_route.wrap

let toward (leg : Sv_rules.Route_legs.leg) ~sight =
  let edge name (of_sight : Way_shown.sight -> float) =
    Option.map of_sight (sight name)
  in
  match leg.toward with
  | None -> None
  | Some (To name) -> edge name Way_shown.middle
  | Some (Pass { landmark; on = Right }) -> edge landmark (fun s -> s.left)
  | Some (Pass { landmark; on = Left }) -> edge landmark (fun s -> s.right)

let in_picture leg look = toward leg ~sight:(Way_shown.sight_of look)

let middle = function
  | [] -> None
  | first :: _ as headings ->
      let off = List.map (fun h -> wrap (h -. first)) headings in
      let sorted = List.sort Float.compare off in
      List.nth_opt sorted (List.length sorted / 2)
      |> Option.map (fun off -> wrap (first +. off))
