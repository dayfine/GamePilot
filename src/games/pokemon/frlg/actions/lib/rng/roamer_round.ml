(* The roamer search's door rounds: a pure policy, not in the fork
   (encounter_roamer, PokemonFRLG_RngNavigation.cpp, flies back every fifth
   turn instead). *)

(* pokefirered wild_encounter.c: a grass check passes Route 1's rate (21 x 16
   in 1600) and then the roamer's quarter when it is there; the first six
   checks after a map loads mostly fail (HandleWildEncounterCooldown), two of
   them the walk's steps into the grass. *)
let roamer_per_check = 0.0525
let cooldown_checks = 4
let check_ms = 183

(* Out of the house and back less the spin, the walks by taps (Roamer_door):
   an estimate from the taps and two warps. A Fly cycle's is 45.5 s and the
   step up. *)
let round_ms = 15000
let fly_round_ms = 47500

let find_chance ~q ~cooldown checks =
  1. -. ((1. -. q) ** float_of_int (max 0 (checks - cooldown)))

let find_rate ~q ~cooldown ~check_ms ~round_ms checks =
  find_chance ~q ~cooldown checks
  /. float_of_int ((checks * check_ms) + round_ms)

let most_checks = 200

let best_checks ~round_ms =
  let rate =
    find_rate ~q:roamer_per_check ~cooldown:cooldown_checks ~check_ms ~round_ms
  in
  List.fold_left
    (fun best n -> if rate n > rate best then n else best)
    1
    (List.init most_checks (fun i -> i + 1))

let spin_checks = 40
let max_rounds = 250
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

type repel = No_repel | Unknown | Left of int

let used = function
  | None -> No_repel
  | Some repel -> (
      match repel_steps repel with Some n -> Left n | None -> Unknown)

let spend repel steps =
  match repel with Left n -> Left (max 0 (n - steps)) | r -> r

let burn_first repel ~round_steps =
  match repel with Left n -> n < round_steps | No_repel | Unknown -> false

(* Steps a round's count may run high by, over the rounds since a Repel. *)
let burn_margin = 16
let burn_limit = function Left n -> n + burn_margin | No_repel | Unknown -> 0
