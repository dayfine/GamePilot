let least_pivot = 1e-12

let largest_below rows k =
  let best = ref k in
  for i = k + 1 to Array.length rows - 1 do
    if Float.abs rows.(i).(k) > Float.abs rows.(!best).(k) then best := i
  done;
  !best

let swapped rows i k =
  let row = rows.(i) in
  rows.(i) <- rows.(k);
  rows.(k) <- row

let clear_below rows k =
  for i = k + 1 to Array.length rows - 1 do
    let share = rows.(i).(k) /. rows.(k).(k) in
    rows.(i) <- Array.map2 (fun v p -> v -. (share *. p)) rows.(i) rows.(k)
  done

(* Each row carries its right-hand side as its last number. *)
let rec to_steps rows k =
  if k = Array.length rows then true
  else (
    swapped rows (largest_below rows k) k;
    Float.abs rows.(k).(k) > least_pivot
    &&
    (clear_below rows k;
     to_steps rows (k + 1)))

let from_steps rows =
  let n = Array.length rows in
  let found = Array.make n 0. in
  for i = n - 1 downto 0 do
    let known = ref 0. in
    for k = i + 1 to n - 1 do
      known := !known +. (rows.(i).(k) *. found.(k))
    done;
    found.(i) <- (rows.(i).(n) -. !known) /. rows.(i).(i)
  done;
  found

let solve rows right =
  let rows = Array.map2 (fun row v -> Array.append row [| v |]) rows right in
  if to_steps rows 0 then Some (from_steps rows) else None
