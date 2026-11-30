type t = { width : int; height : int; table : float array }

(* [table] has one more row and column than the map, all zero. *)
let make ~width ~height map =
  let stride = width + 1 in
  let table = Array.make (stride * (height + 1)) 0. in
  for y = 1 to height do
    let row = ref 0. in
    for x = 1 to width do
      row := !row +. map.(((y - 1) * width) + x - 1);
      table.((y * stride) + x) <- table.(((y - 1) * stride) + x) +. !row
    done
  done;
  { width; height; table }

let sum t ~x ~y ~w ~h =
  let stride = t.width + 1 in
  let at x y = t.table.((y * stride) + x) in
  at (x + w) (y + h) -. at x (y + h) -. at (x + w) y +. at x y

(* The largest window sum among the windows [keep] accepts. *)
let best_kept t ~w ~h ~keep =
  let best = ref None in
  for y = 0 to t.height - h do
    for x = 0 to t.width - w do
      if keep x y then
        let s = sum t ~x ~y ~w ~h in
        match !best with
        | Some (b, _, _) when b >= s -> ()
        | _ -> best := Some (s, x, y)
    done
  done;
  !best

let best t ~w ~h = best_kept t ~w ~h ~keep:(fun _ _ -> true)

let apart_from kept ~apart x y =
  List.for_all
    (fun (_, kx, ky) -> max (abs (x - kx)) (abs (y - ky)) >= apart)
    kept

let best_apart t ~w ~h ~count ~apart =
  let rec go kept n =
    if n = 0 then List.rev kept
    else
      match best_kept t ~w ~h ~keep:(apart_from kept ~apart) with
      | None -> List.rev kept
      | Some b -> go (b :: kept) (n - 1)
  in
  go [] count
