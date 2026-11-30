type t = int list

let max_history = 10
let max_miss = 10
let empty = []

let of_implied_offsets offsets =
  List.filteri (fun i _ -> i < max_history) offsets

let implied_offsets t = t

let record t ~used_offset ~miss =
  if abs miss > max_miss then t
  else of_implied_offsets ((used_offset + miss) :: t)

let estimate = function
  | [] -> None
  | t ->
      let sorted = List.sort compare t |> Array.of_list in
      let n = Array.length sorted in
      let upper = sorted.(n / 2) and lower = sorted.((n - 1) / 2) in
      (* Of the two middles, the one nearer zero: the smaller correction. *)
      Some (if abs lower <= abs upper then lower else upper)
