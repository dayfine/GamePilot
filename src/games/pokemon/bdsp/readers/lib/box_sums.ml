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

let best t ~w ~h =
  let best = ref None in
  for y = 0 to t.height - h do
    for x = 0 to t.width - w do
      let s = sum t ~x ~y ~w ~h in
      match !best with
      | Some (b, _, _) when b >= s -> ()
      | _ -> best := Some (s, x, y)
    done
  done;
  !best
