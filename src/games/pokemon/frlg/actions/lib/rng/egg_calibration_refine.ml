(* Port of the egg calibration's refine, PokemonFRLG_RngLoopRoutines.cpp; the
   candy and the reading again are Rng_candy_refinement's game steps. *)

(* Differs: each candied reading narrows the pairs found so far (the fork
   searches again with its filters' IV ranges, kept across levels: the same
   pairs); a candy that fails, or a reading that fails after it, keeps the
   pairs, as the fork's search on unchanged filters does; the egg's slot is the
   candies' (the fork takes the last party slot). *)

module H = Frlg_rng.Rng_calibration_history
module EH = Frlg_rng.Egg_calibration_histories
module EM = Frlg_rng.Egg_miss_search
module MS = Frlg_rng.Rng_miss_search
module ES = Frlg_rng.Egg_search

type options = {
  take_first : bool;
  advance_radius : int;
  history_settles_ties : bool;
  attempts_settle_ties : bool;
  confirm_lone : bool;
}

let held_options =
  {
    take_first = true;
    advance_radius = 1;
    history_settles_ties = true;
    attempts_settle_ties = true;
    confirm_lone = false;
  }

let pickup_options =
  {
    take_first = false;
    advance_radius = 2;
    history_settles_ties = false;
    attempts_settle_ties = false;
    confirm_lone = true;
  }

type search = {
  pairs : MS.observation -> EM.hit list;
  indistinguishable : EM.hit list -> bool;
}

type result = { hits : H.state list; uncertain : H.uncertain; history : H.t }

(* What tells two eggs apart: nature, gender, IVs. *)
let looks ~gender_threshold ?parents (h : EM.hit) =
  let gender =
    Frlg_rng.Base_stats.gender_of_pid ~pid:h.egg.pid ~gender_threshold
  in
  let ivs =
    match parents with
    | Some p -> `Ivs (ES.pokemon_of_egg h.egg p).ivs
    | None -> `Own (h.egg.ivs, h.egg.inheritance)
  in
  (h.egg.nature, gender, ivs)

let indistinguishable ~gender_threshold ?parents = function
  | [] | [ _ ] -> true
  | first :: rest ->
      let looks = looks ~gender_threshold ?parents in
      let a = looks first in
      List.for_all (fun h -> looks h = a) rest

let states opts hits =
  EH.states_from_pairs ~take_first:opts.take_first
    (List.map
       (fun (h : EM.hit) -> (H.state_of h.held, H.state_of h.pickup))
       hits)

(* The pickup's method too: another method on the same frames is another egg, so
   an egg that fits by one method at one level and by another at the next fits
   neither. *)
let same_pair (a : EM.hit) (b : EM.hit) =
  H.state_of a.held = H.state_of b.held
  && H.state_of a.pickup = H.state_of b.pickup
  && a.pickup.rng_method = b.pickup.rng_method

(* The pairs that also show the new reading. *)
let narrow s obs pairs =
  let again = s.pairs obs in
  List.filter (fun p -> List.exists (same_pair p) again) pairs

(* One candy and the search after it; the pairs unchanged when it failed. *)
let candy ~log (c : Rng_candy_refinement.candies) s pairs =
  let slot = c.slot in
  if not (c.steps.use_rare_candy ~slot) then (
    log "Failed to use Rare Candy.";
    (true, pairs))
  else
    match c.steps.read_miss ~slot with
    | None ->
        log "The Summary after the Rare Candy did not read.";
        (true, pairs)
    | Some miss -> (false, narrow s miss.observation pairs)

(* Candies until [update] finishes; [to_confirm]: a lone match, not recorded
   when its candy fails. *)
let rec candied ~log (cs : Rng_candy_refinement.candies) s ~to_confirm ~update i
    pairs (r : H.update) =
  let candies = cs.max_rare_candies in
  if r.finished || i >= candies then (pairs, r)
  else
    match candy ~log cs s pairs with
    | true, pairs when to_confirm ->
        log "The match was not confirmed: not recorded.";
        (pairs, { r with finished = true })
    | failed, pairs ->
        let force_finish =
          failed || i = candies - 1 || s.indistinguishable pairs
        in
        update ~force_finish r.uncertain r.history pairs
        |> candied ~log cs s ~to_confirm ~update (i + 1) pairs

let refine ~log (cs : Rng_candy_refinement.candies) s opts u h ~max_length c obs
    =
  let candies = cs.max_rare_candies in
  let update ~force_finish (u : H.uncertain) (h : H.t) pairs =
    H.update ~history_settles_ties:opts.history_settles_ties
      ~attempts_settle_ties:opts.attempts_settle_ties ~log u h ~max_length c
      ~max_advance_possibilities:1 ~advance_radius:opts.advance_radius
      ~force_finish (states opts pairs)
  in
  let pairs = s.pairs obs in
  let alike = H.all_equal (states opts pairs) || s.indistinguishable pairs in
  let to_confirm = opts.confirm_lone && candies > 0 && pairs <> [] && alike in
  let first : H.update =
    if to_confirm then { finished = false; uncertain = u; history = h }
    else update ~force_finish:(candies = 0 || alike) u h pairs
  in
  let pairs, r = candied ~log cs s ~to_confirm ~update 0 pairs first in
  { hits = states opts pairs; uncertain = r.uncertain; history = r.history }
