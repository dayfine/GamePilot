(* 02.21's console runs (2026-12-06, Scarlet, day): wild Pokémon icons south
   of Area One Central's Pokémon Center hid the N, and the turn failed. On
   those frames the best angle scored 0.61 to 0.65 at 30 degrees, where the N
   showed under the icons, and the best angle over 30 degrees away 0.31; where
   the N read (132 degrees), the match's best was 130 at 0.52, the next 0.24.
   Over 32 frames of three runs there where the radar read the N, the best
   angle was within 6 degrees of it every time, the weakest at 0.39 with a
   0.06 margin (a flat stretch south of the Center): hence the low bars. *)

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
