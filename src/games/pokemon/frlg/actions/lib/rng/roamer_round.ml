(* The roamer search's rounds at the Pallet Town / Route 1 border: a pure
   policy, not in the fork (encounter_roamer, PokemonFRLG_RngNavigation.cpp,
   flies back every fifth turn instead). *)

(* The model's numbers. A grass check starts a battle at Route 1's land rate
   x16 in 2880 (about 12% at rate 21), a quarter of them the roamer's when it
   is on Route 1: about 3%. A turn of the spin is 183 ms; a crossing, a step
   down and one up of 600 ms each, with their reads, about 1230 ms. *)
let roamer_per_check = 0.03
let check_ms = 183
let cross_ms = 1230

let find_rate ~q ~check_ms ~cross_ms checks =
  let n = float_of_int checks in
  (1. -. ((1. -. q) ** n))
  /. ((n *. float_of_int check_ms) +. float_of_int cross_ms)

let most_checks = 120

let best_checks ~q ~check_ms ~cross_ms =
  let rate = find_rate ~q ~check_ms ~cross_ms in
  List.fold_left
    (fun best n -> if rate n > rate best then n else best)
    1
    (List.init most_checks (fun i -> i + 1))

(* 20 turns, 3.7 s: the model's best is 19 at these numbers, and 15 to 25 are
   within 2% of it. *)
let spin_checks = 20
let max_rounds = 1000
let repel_lasts_steps = 100
let super_repel_lasts_steps = 200
let max_repel_lasts_steps = 250

let repel_lasts =
  [
    ("repel", repel_lasts_steps);
    ("super-repel", super_repel_lasts_steps);
    ("max-repel", max_repel_lasts_steps);
  ]

let repel_steps repel = List.assoc_opt repel repel_lasts

(* The walk from Pallet Town's Fly spot (about 15 tiles) and a few rounds more
   than the longest Repel lasts. *)
let lost_slack_steps = 24

let lost_after repels =
  match List.filter_map repel_steps repels with
  | [] -> None
  | steps -> Some (List.fold_left max 0 steps + lost_slack_steps)

type seen = Clear | Box
type next = Go_on | Renew_repel | Fly_back

let after_step ~lost_after ~steps = function
  | Box -> Renew_repel
  | Clear -> (
      match lost_after with
      | Some limit when steps > limit -> Fly_back
      | Some _ | None -> Go_on)

let max_arrivals = 3

type arrival = Arrived | Fly_again | Give_up

let after_arrival ~tries = function
  | Clear -> Arrived
  | Box when tries + 1 < max_arrivals -> Fly_again
  | Box -> Give_up
