type t = { x : float; y : float }

let distance_sq a b =
  let dx = b.x -. a.x and dy = b.y -. a.y in
  (dx *. dx) +. (dy *. dy)

let distance a b = Float.sqrt (distance_sq a b)

let nearest ~centre from items =
  List.fold_left
    (fun best item ->
      match best with
      | Some kept
        when distance_sq from (centre kept) <= distance_sq from (centre item) ->
          best
      | _ -> Some item)
    None items
