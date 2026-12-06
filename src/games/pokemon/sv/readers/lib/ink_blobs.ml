let neighbours8 =
  [ (-1, -1); (0, -1); (1, -1); (-1, 0); (1, 0); (-1, 1); (0, 1); (1, 1) ]

let neighbours4 = [ (0, -1); (-1, 0); (1, 0); (0, 1) ]

(* The unlabelled [want] neighbours of [(px, py)], labelled [label] now. *)
let fresh ~w ~h ~want ~steps labels label (px, py) =
  let take (dx, dy) =
    let nx = px + dx and ny = py + dy in
    let free =
      nx >= 0 && ny >= 0 && nx < w && ny < h
      && labels.((ny * w) + nx) = 0
      && want nx ny
    in
    if free then labels.((ny * w) + nx) <- label;
    if free then Some (nx, ny) else None
  in
  List.filter_map take steps

let flood ~w ~h ~want ~steps labels label (x, y) =
  labels.((y * w) + x) <- label;
  let rec go acc = function
    | [] -> acc
    | p :: rest -> go (p :: acc) (fresh ~w ~h ~want ~steps labels label p @ rest)
  in
  go [] [ (x, y) ]

let components ~w ~h ~want ~steps =
  let labels = Array.make (w * h) 0 in
  let found = ref [] in
  for i = 0 to (w * h) - 1 do
    let x = i mod w and y = i / w in
    if labels.(i) = 0 && want x y then
      found :=
        flood ~w ~h ~want ~steps labels (List.length !found + 1) (x, y)
        :: !found
  done;
  List.rev !found

type extent = { x0 : int; y0 : int; x1 : int; y1 : int }

let extent pts =
  List.fold_left
    (fun e (x, y) ->
      { x0 = min e.x0 x; y0 = min e.y0 y; x1 = max e.x1 x; y1 = max e.y1 y })
    { x0 = max_int; y0 = max_int; x1 = min_int; y1 = min_int }
    pts
