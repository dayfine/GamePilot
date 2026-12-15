(* refine_egg_calibration over a fake search: a single pair is decided at
   once, two pairs take Rare Candies until a reading tells them apart, and
   the held side or the pickup side is what the history keeps. *)

open Frlg_actions
module R = Egg_calibration_refine
module H = Frlg_rng.Rng_calibration_history
module MS = Frlg_rng.Rng_miss_search

let check name ok =
  if not ok then (
    Printf.eprintf "FAIL %s\n%!" name;
    exit 1)

let st seed advance = Frlg_rng.Rng_state.of_seed ~seed ~advance Any

let pair held pickup : Frlg_rng.Egg_miss_search.hit =
  let held = st 0x10 held and pickup = st 0x10 pickup in
  {
    held;
    pickup;
    egg = Frlg_rng.Egg_search.generate ~held ~pickup;
    held_delta = 0;
    pickup_delta = 0;
    shiny = Normal;
  }

let obs level : MS.observation =
  { nature = None; gender = Unknown; level; stats = None }

(* Level 5 shows both pairs, level 6 only the first. *)
let search a b =
  {
    R.pairs = (fun o -> if o.level <= 5 then [ a; b ] else [ a ]);
    indistinguishable = (fun _ -> false);
  }

let steps candies =
  let level = ref 5 in
  {
    R.use_rare_candy =
      (fun () ->
        incr candies;
        incr level;
        true);
    read_again = (fun () -> Some (obs !level));
    log = ignore;
  }

let refine ?(candies = 3) opts s used =
  R.refine (steps used) s opts H.empty_uncertain H.empty ~max_length:10
    Frlg_rng.Rng_timings.no_calibrations ~candies (obs 5)

let advances (r : R.result) =
  List.map (fun (_, (s : H.state)) -> s.advance) r.history.entries

let () =
  let a = pair 100 3000 and b = pair 140 3050 in
  let used = ref 0 in
  let r = refine R.held_options (search a a) used in
  check "one pair: no candy, decided" (!used = 0 && advances r = [ 100 ]);
  let used = ref 0 in
  let r = refine R.held_options (search a b) used in
  check "two pairs: one candy tells them apart"
    (!used = 1 && advances r = [ 100 ] && r.uncertain.attempts = []);
  let used = ref 0 in
  let r = refine R.pickup_options (search a b) used in
  check "the pickup side kept" (advances r = [ 3000 ]);
  let used = ref 0 in
  let r = refine ~candies:0 R.held_options (search a b) used in
  check "no candies: forced, a tie left uncertain"
    (!used = 0 && advances r = [] && List.length r.uncertain.attempts = 1);
  check "one egg is indistinguishable"
    (R.indistinguishable ~gender_threshold:31 [ a ]);
  check "the same pair twice is indistinguishable"
    (R.indistinguishable ~gender_threshold:31 [ a; a ])
