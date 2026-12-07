(* Where the radar's N reads, the best angle lies within 6 degrees of it, but
   over flat ground it may score only 0.39 and beat the next angle by 0.06:
   hence the low bars. *)

type search = {
  reach_px : float;
  coarse_deg : int;
  fine_deg : int;
  min_score : float;
  margin : float;
  apart_deg : int;
}

let search =
  {
    reach_px = 32.;
    coarse_deg = 10;
    fine_deg = 5;
    min_score = 0.35;
    margin = 0.05;
    apart_deg = 30;
  }

let full_turn = 360
let radians deg = float_of_int deg *. 2. *. Float.pi /. float_of_int full_turn
let wrap deg = ((deg mod full_turn) + full_turn) mod full_turn

let apart a b =
  let d = abs (wrap (a - b)) in
  min d (full_turn - d)

let score_at reference ~around m deg =
  match
    Minimap_position.read_masked_match ~around:(around, search.reach_px)
      reference ~north_rad:(radians deg) m
  with
  | Some r -> (deg, r.score)
  | None -> (deg, -1.)

let best = function
  | [] -> None
  | x :: rest ->
      Some (List.fold_left (fun a b -> if snd b > snd a then b else a) x rest)

let degrees ~from ~upto ~step =
  List.init (((upto - from) / step) + 1) (fun i -> wrap (from + (i * step)))

(* The best angle when it scores [min_score] and beats every coarse angle
   over [apart_deg] from it by [margin]. *)
let confident coarse (deg, s) =
  let rivals =
    List.filter (fun (d, _) -> apart d deg > search.apart_deg) coarse
  in
  let rival = Option.fold ~none:(-1.) ~some:snd (best rivals) in
  if s >= search.min_score && s -. rival >= search.margin then
    Some (radians deg)
  else None

let coarse_degrees =
  degrees ~from:0 ~upto:(full_turn - search.coarse_deg) ~step:search.coarse_deg

let fine_degrees top =
  degrees ~from:(top - search.fine_deg) ~upto:(top + search.fine_deg) ~step:1

let read reference ~around m =
  let score = score_at reference ~around m in
  let coarse = List.map score coarse_degrees in
  let fine (top, _) = best (List.map score (fine_degrees top)) in
  Option.bind (Option.bind (best coarse) fine) (confident coarse)
