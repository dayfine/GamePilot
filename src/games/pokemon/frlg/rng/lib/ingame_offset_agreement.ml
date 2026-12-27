(* Each miss is a chance per offset: that of landing on one of the advances it
   names, given the spread of landings about the aim. The misses' chances
   multiply; an offset's weight adds up its neighbours', which the jitter cannot
   tell apart from it, so a neighbour is never a rival. *)

module Weights = Map.Make (Int)

(* The spread of a console's landings about their aim, in advances; [stray] is
   the chance, per advance, of a landing anywhere else. *)
type landings = { sigma : float; reach : int; stray : float }

let landings = { sigma = 1.5; reach = 6; stray = 0.005 }

(* An offset is chosen when at least [misses] misses, and [of_misses] of them
   all, name it within [radius]; when it holds [share] of all the weight, and
   [over_used] times the weight of the offset in use. *)
type bar = {
  radius : int;
  misses : int;
  of_misses : float;
  share : float;
  over_used : float;
}

let bar =
  { radius = 2; misses = 3; of_misses = 0.66; share = 0.33; over_used = 50.0 }

(* How far, in advances, an offset usually moves: farther ones start less
   likely, but no distance rules one out. *)
let usual_move = 20.0
let square x = x *. x

let landing_chance =
  let total = landings.sigma *. sqrt (2.0 *. Float.pi) in
  fun off ->
    if abs off > landings.reach then 0.0
    else exp (-.square (float_of_int off /. landings.sigma) /. 2.0) /. total

let miss_chance offset miss =
  List.fold_left
    (fun sum implied -> sum +. landing_chance (offset - implied))
    landings.stray miss

let log_weight ~used misses offset =
  let start = 1.0 +. square (float_of_int (offset - used) /. usual_move) in
  List.fold_left
    (fun sum miss -> sum +. log (miss_chance offset miss))
    (-.log start)
    misses

let around offset =
  List.init ((2 * bar.radius) + 1) (fun i -> offset - bar.radius + i)

(* The weight of each offset a miss names, the one in use, and their
   neighbours; all together 1. *)
let weights ~used misses =
  let logs =
    List.concat_map around (used :: List.concat misses)
    |> List.sort_uniq compare
    |> List.map (fun offset -> (offset, log_weight ~used misses offset))
  in
  let top = List.fold_left (fun m (_, l) -> Float.max m l) neg_infinity logs in
  let scaled = List.map (fun (offset, l) -> (offset, exp (l -. top))) logs in
  let total = List.fold_left (fun sum (_, w) -> sum +. w) 0.0 scaled in
  Weights.of_seq
    (List.to_seq (List.map (fun (offset, w) -> (offset, w /. total)) scaled))

let weight_near weights offset =
  List.fold_left
    (fun sum o -> sum +. Option.value ~default:0.0 (Weights.find_opt o weights))
    0.0 (around offset)

(* The heaviest offset with its weight; a tie goes nearest the one in use. *)
let heaviest ~used weights =
  Weights.bindings weights
  |> List.map (fun (offset, _) -> (offset, weight_near weights offset))
  |> List.fold_left
       (fun (best, most) (offset, w) ->
         let nearer = abs (offset - used) < abs (best - used) in
         if w > most || (w = most && nearer) then (offset, w) else (best, most))
       (used, weight_near weights used)

let names offset miss =
  List.exists (fun implied -> abs (implied - offset) <= bar.radius) miss

(* A lone offset again is the console landing there again; the same list again
   is the same Pokémon, which tells nothing new. *)
let distinct misses =
  let lone, several =
    List.map (List.sort_uniq compare) misses
    |> List.filter (fun miss -> miss <> [])
    |> List.partition (fun miss -> List.length miss = 1)
  in
  lone @ List.sort_uniq compare several

let agreed ~used misses =
  let misses = distinct misses in
  let weights = weights ~used misses in
  let best, weight = heaviest ~used weights in
  let naming = List.length (List.filter (names best) misses) in
  let of_misses = bar.of_misses *. float_of_int (List.length misses) in
  if
    naming >= bar.misses
    && float_of_int naming >= of_misses
    && weight >= bar.share
    && weight >= bar.over_used *. weight_near weights used
  then Some best
  else None
