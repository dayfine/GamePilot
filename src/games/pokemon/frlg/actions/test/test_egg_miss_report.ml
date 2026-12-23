(* A hatched egg's report: the miss search's windows around the target and the
   Summary's reading described. *)

open OUnit2
open Matchers
open Frlg_actions
module R = Frlg_rng

let int = equal_to ~printer:string_of_int
let bool = equal_to ~printer:string_of_bool
let st seed advance = R.Rng_state.of_seed ~seed ~advance Any
let seeds = [| 0x10; 0x20; 0x30; 0x40; 0x50; 0x60; 0x70 |]

let target : R.Egg_target.t =
  {
    held = st 0x20 300;
    pickup = st 0x99 1000;
    pid = 0;
    shiny = Star;
    shiny_advances = [ 1000 ];
  }

let held, pickup = Egg_miss_report.windows ~seeds target

(* The target seed first, then its table neighbours (3 rows each side, cut at
   the table's start). *)
let window_tests =
  [
    ( "the held window: the target seed, then its neighbours" >:: fun _ ->
      assert_that held.seeds
        (elements_are [ int 0x20; int 0x10; int 0x30; int 0x40; int 0x50 ]) );
    ( "the held window aims at the target advance" >:: fun _ ->
      assert_that held.target_advance (int 300) );
    ( "the held window is 64 each side" >:: fun _ ->
      assert_that held.radius (int 64) );
    ( "a pickup seed not in the table is searched alone" >:: fun _ ->
      assert_that pickup.seeds (elements_are [ int 0x99 ]) );
    ( "the pickup window is 128 each side" >:: fun _ ->
      assert_that pickup.radius (int 128) );
  ]

(* The hatched Squirtle of 2026-12-13-00k-egg-hatch-testing-1 (h06, h07). *)
let obs : R.Rng_miss_search.observation =
  {
    nature = Some 8;
    gender = Male;
    level = 5;
    stats = Some { hp = 20; atk = 11; def = 13; spa = 9; spd = 12; spe = 10 };
  }

let squirtle : R.Base_stats.entry =
  {
    base = { hp = 44; atk = 48; def = 65; spa = 50; spd = 64; spe = 43 };
    gender_threshold = 30;
  }

let ranges =
  "IVs HP 12-31, Atk 24-31, Def 10-29, SpA 0-31, SpD 12-31, Spe 14-31"

let ends_with suffix s =
  let n = String.length s and k = String.length suffix in
  n >= k && String.sub s (n - k) k = suffix

let describe_tests =
  [
    ( "the reading ends with the IVs its stats allow" >:: fun _ ->
      assert_that
        (ends_with ranges
           (Egg_miss_report.describe (Some squirtle) ~species:"squirtle" obs))
        (bool true) );
    ( "without base stats, the reading alone" >:: fun _ ->
      assert_that
        (String.contains
           (Egg_miss_report.describe None ~species:"squirtle" obs)
           ';')
        (bool false) );
  ]

let () = run_test_tt_main ("egg_miss_report" >::: window_tests @ describe_tests)
