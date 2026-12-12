(* The roamer search's gate rounds: the spin's length from its model, the
   Repel's steps counted, and when they are walked off inside the gate. *)

open OUnit2
open Matchers
open Frlg_actions
module R = Roamer_round

let int = equal_to ~printer:string_of_int

let rate ~round_ms =
  R.find_rate ~q:R.roamer_per_check ~cooldown:R.cooldown_checks
    ~check_ms:R.check_ms ~round_ms

let relative ~round_ms n =
  rate ~round_ms n /. rate ~round_ms (R.best_checks ~round_ms)

let spin_tests =
  [
    ( "a gate round's best spin is 38 checks" >:: fun _ ->
      assert_that (R.best_checks ~round_ms:R.round_ms) (int 38) );
    ( "the spin is within 1% of the best" >:: fun _ ->
      assert_that
        (relative ~round_ms:R.round_ms R.spin_checks)
        (gt (module Float_ord) 0.99) );
    ( "a 4 s spin loses over 10%" >:: fun _ ->
      assert_that (relative ~round_ms:R.round_ms 22) (lt (module Float_ord) 0.9)
    );
    ( "a Fly cycle wants a longer spin" >:: fun _ ->
      assert_that (R.best_checks ~round_ms:R.fly_round_ms) (int 59) );
    ( "no find inside the cooldown" >:: fun _ ->
      assert_that
        (R.find_chance ~q:R.roamer_per_check ~cooldown:R.cooldown_checks
           R.cooldown_checks)
        (float_equal 0.) );
    ( "the spin is pairs of turns" >:: fun _ ->
      assert_that (R.spin_checks mod 2) (int 0) );
  ]

let repel_tests =
  [
    ( "a Max Repel leaves 250 steps" >:: fun _ ->
      assert_that (R.used (Some "max-repel")) (equal_to (R.Left 250)) );
    ( "no Repel used: none" >:: fun _ ->
      assert_that (R.used None) (equal_to R.No_repel) );
    ( "an unknown item: steps unknown" >:: fun _ ->
      assert_that (R.used (Some "potion")) (equal_to R.Unknown) );
    ( "steps are spent down to none" >:: fun _ ->
      assert_that (R.spend (R.Left 20) 28) (equal_to (R.Left 0)) );
    ( "no Repel spends nothing" >:: fun _ ->
      assert_that (R.spend R.No_repel 28) (equal_to R.No_repel) );
    ( "a round's steps left: walk on" >:: fun _ ->
      assert_that (R.burn_first (R.Left 28) ~round_steps:28) (equal_to false) );
    ( "fewer than a round's: walk them off inside" >:: fun _ ->
      assert_that (R.burn_first (R.Left 27) ~round_steps:28) (equal_to true) );
    ( "unknown steps: no walking off" >:: fun _ ->
      assert_that (R.burn_first R.Unknown ~round_steps:28) (equal_to false) );
    ( "the walk-off stops past the steps left and a margin" >:: fun _ ->
      assert_that (R.burn_limit (R.Left 10)) (gt (module Int_ord) 10) );
  ]

let walk_tests =
  [
    ( "a round walks 8 tiles and the gate's 2 warps" >:: fun _ ->
      assert_that Roamer_walk.round_steps (int 10) );
    ( "Celadon's Fly spot is 35 tiles from the gate" >:: fun _ ->
      assert_that Roamer_walk.fly_steps (int 35) );
    ( "a Max Repel lasts 25 rounds" >:: fun _ ->
      assert_that (250 / Roamer_walk.round_steps) (int 25) );
  ]

let () =
  run_test_tt_main ("roamer_round" >::: spin_tests @ repel_tests @ walk_tests)
