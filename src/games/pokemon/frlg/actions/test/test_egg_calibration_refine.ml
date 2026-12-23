(* Egg_calibration_refine over a fake search: a single pair is decided at
   once, two pairs take Rare Candies until a reading tells them apart, a failed
   candy or none at all leaves the tie uncertain, and the held side or the
   pickup side is what the history keeps. *)

open OUnit2
open Matchers
open Frlg_actions
module R = Egg_calibration_refine
module H = Frlg_rng.Rng_calibration_history
module MS = Frlg_rng.Rng_miss_search

let st seed advance = Frlg_rng.Rng_state.of_seed ~seed ~advance Any

let pair ?(rng_method = Frlg_rng.Rng_state.Any) held pickup :
    Frlg_rng.Egg_miss_search.hit =
  let held = st 0x10 held in
  let pickup =
    Frlg_rng.Rng_state.of_seed ~seed:0x10 ~advance:pickup rng_method
  in
  {
    held;
    pickup;
    egg = Frlg_rng.Egg_search.generate ~held ~pickup;
    held_delta = 0;
    pickup_delta = 0;
    shiny = Normal;
  }

let a = pair 100 3000
let b = pair 140 3050

let obs level : MS.observation =
  { nature = None; gender = Unknown; level; stats = None }

(* Level 5 shows both pairs, level 6 only the first. *)
let search a b =
  {
    R.pairs = (fun o -> if o.level <= 5 then [ a; b ] else [ a ]);
    indistinguishable = (fun _ -> false);
  }

let egg_slot = 6

(* Fake candies on the egg's slot: [used] counts those that worked; each levels
   the egg once. *)
let fake_game_steps ?(ok = true) ~used ~slots () :
    Rng_candy_refinement.game_steps =
  {
    use_rare_candy =
      (fun ~slot ->
        slots := slot :: !slots;
        if ok then incr used;
        ok);
    read_miss =
      (fun ~slot:_ -> Some { species = None; observation = obs (5 + !used) });
  }

type run = { result : R.result; used : int; slots : int list }

let refine ?ok ?(max_rare_candies = 3) opts s =
  let used = ref 0 and slots = ref [] in
  let steps = fake_game_steps ?ok ~used ~slots () in
  let result =
    R.refine ~log:ignore
      { max_rare_candies; steps; slot = egg_slot }
      s opts H.empty_uncertain H.empty ~max_length:10
      Frlg_rng.Rng_timings.no_calibrations (obs 5)
  in
  { result; used = !used; slots = !slots }

let advances (r : R.result) =
  List.map (fun (_, (s : H.state)) -> s.advance) r.history.entries

let int = equal_to ~printer:string_of_int

let ints =
  equal_to ~printer:(fun l -> String.concat "; " (List.map string_of_int l))

let bool = equal_to ~printer:string_of_bool
let one_pair = lazy (refine R.held_options (search a a))
let two_pairs = lazy (refine R.held_options (search a b))
let no_candies = lazy (refine ~max_rare_candies:0 R.held_options (search a b))

(* Level 5 fits by Method 1 and level 6 by Method 4, on the same frames. *)
let two_methods =
  let m1 = pair ~rng_method:Method1 100 3000 in
  let m4 = pair ~rng_method:Method4 100 3000 in
  let search =
    {
      R.pairs = (fun o -> if o.level <= 5 then [ m1; b ] else [ m4 ]);
      indistinguishable = (fun _ -> false);
    }
  in
  lazy (refine R.held_options search)

let lone_pickup = lazy (refine R.pickup_options (search a a))

(* A match at level 5 that level 6 does not show. *)
let chance =
  {
    R.pairs = (fun o -> if o.level <= 5 then [ a ] else []);
    indistinguishable = (fun _ -> false);
  }

let failed = lazy (refine ~ok:false R.held_options (search a b))

let tests =
  [
    ( "one pair: no candy" >:: fun _ ->
      assert_that (Lazy.force one_pair).used (int 0) );
    ( "one pair: decided at once" >:: fun _ ->
      assert_that (advances (Lazy.force one_pair).result) (ints [ 100 ]) );
    ( "two pairs: one candy tells them apart" >:: fun _ ->
      assert_that (Lazy.force two_pairs).used (int 1) );
    ( "two pairs: the candy goes to the egg's slot" >:: fun _ ->
      assert_that (Lazy.force two_pairs).slots (ints [ egg_slot ]) );
    ( "two pairs: the held side of the one left is decided" >:: fun _ ->
      assert_that (advances (Lazy.force two_pairs).result) (ints [ 100 ]) );
    ( "two pairs: nothing left uncertain" >:: fun _ ->
      assert_that (Lazy.force two_pairs).result.uncertain.attempts is_empty );
    ( "the same frames by another method are another egg: no hit" >:: fun _ ->
      assert_that (advances (Lazy.force two_methods).result) (ints []) );
    ( "the pickup options keep the pickup side" >:: fun _ ->
      let r = refine R.pickup_options (search a b) in
      assert_that (advances r.result) (ints [ 3000 ]) );
    ( "a lone pickup match: one candy confirms it" >:: fun _ ->
      assert_that (Lazy.force lone_pickup).used (int 1) );
    ( "a lone pickup match confirmed: decided" >:: fun _ ->
      assert_that (advances (Lazy.force lone_pickup).result) (ints [ 3000 ]) );
    ( "a lone pickup match the candy refutes: no hit" >:: fun _ ->
      assert_that (advances (refine R.pickup_options chance).result) (ints [])
    );
    ( "a lone pickup match whose candy failed: no hit" >:: fun _ ->
      let r = refine ~ok:false R.pickup_options (search a a) in
      assert_that (advances r.result) (ints []) );
    ( "a lone pickup match with no candies to use: decided" >:: fun _ ->
      let r = refine ~max_rare_candies:0 R.pickup_options (search a a) in
      assert_that (advances r.result) (ints [ 3000 ]) );
    ( "no candies: none used" >:: fun _ ->
      assert_that (Lazy.force no_candies).used (int 0) );
    ( "no candies: nothing decided" >:: fun _ ->
      assert_that (advances (Lazy.force no_candies).result) (ints []) );
    ( "no candies: the tie is left uncertain" >:: fun _ ->
      assert_that
        (List.length (Lazy.force no_candies).result.uncertain.attempts)
        (int 1) );
    ( "a failed candy: tried once" >:: fun _ ->
      assert_that (Lazy.force failed).slots (ints [ egg_slot ]) );
    ( "a failed candy: the tie is left uncertain" >:: fun _ ->
      assert_that
        (List.length (Lazy.force failed).result.uncertain.attempts)
        (int 1) );
    ( "one egg is indistinguishable" >:: fun _ ->
      assert_that (R.indistinguishable ~gender_threshold:31 [ a ]) (bool true)
    );
    ( "the same pair twice is indistinguishable" >:: fun _ ->
      assert_that
        (R.indistinguishable ~gender_threshold:31 [ a; a ])
        (bool true) );
  ]

let () = run_test_tt_main ("egg_calibration_refine" >::: tests)
