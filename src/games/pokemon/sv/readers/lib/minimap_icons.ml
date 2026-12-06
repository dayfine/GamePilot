(* 02.21's console run (2026-12-06, Scarlet, day) stood on Area One Central's
   Pokémon Center with four wild Pokémon icons in the ring: the whole ring
   matched (541, 896) at 0.34, the masked ring (601, 900) at 0.93. On 02.20's
   clean night run the masked match never moved and scored the same or
   higher. *)

type rule = { dark : int; reach : int; weak_score : float; min_move : float }

let rule = { dark = 70; reach = 4; weak_score = 0.5; min_move = 6. }
let weak_score = rule.weak_score

(* [true] where [hit] holds within [rule.reach] of [(x, y)] along one axis:
   [step] is 1 for a row, [width] for a column; [at] the coordinate on that
   axis and [len] its length. *)
let near hit ~len ~step ~at i =
  let rec go k =
    k <= rule.reach
    && ((at + k < len && hit (i + (k * step)))
       || (at - k >= 0 && hit (i - (k * step)))
       || go (k + 1))
  in
  go 0

let mask ~width ~height pixels =
  let n = width * height in
  let dark i = Char.code (String.unsafe_get pixels i) < rule.dark in
  let rows =
    Array.init n (fun i -> near dark ~len:width ~step:1 ~at:(i mod width) i)
  in
  Array.init n (fun i ->
      near (Array.get rows) ~len:height ~step:width ~at:(i / width) i)

let masked_wins ~masked_score ~moved =
  masked_score >= rule.weak_score
  && Option.fold ~none:true ~some:(fun d -> d > rule.min_move) moved
