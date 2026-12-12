(* The roamer search's round policy: the spin's length from its model, when a
   Repel is renewed, and when the player is taken for lost and flies back. *)

open OUnit2
open Matchers
open Frlg_actions
module R = Roamer_round

let int = equal_to ~printer:string_of_int

let rate =
  R.find_rate ~q:R.roamer_per_check ~check_ms:R.check_ms ~cross_ms:R.cross_ms

let best =
  R.best_checks ~q:R.roamer_per_check ~check_ms:R.check_ms ~cross_ms:R.cross_ms

let max_repel = R.lost_after [ "max-repel"; "super-repel"; "repel" ]
let after ~steps seen = R.after_step ~lost_after:max_repel ~steps seen

let spin_tests =
  [
    ("the model's best spin is 19 checks" >:: fun _ -> assert_that best (int 19));
    ( "the spin is within 1% of the best" >:: fun _ ->
      assert_that (rate R.spin_checks /. rate best) (gt (module Float_ord) 0.99)
    );
    ( "15 to 25 checks are within 2% of the best" >:: fun _ ->
      assert_that
        (List.for_all (fun n -> rate n /. rate best > 0.98) [ 15; 25 ])
        (equal_to true) );
    ( "the fork's 8 s spin is under 90% of the best" >:: fun _ ->
      assert_that (rate 42 /. rate best) (lt (module Float_ord) 0.9) );
    ( "a slower crossing wants a longer spin" >:: fun _ ->
      assert_that
        (R.best_checks ~q:R.roamer_per_check ~check_ms:R.check_ms ~cross_ms:2080)
        (int 24) );
    ( "the spin is pairs of turns" >:: fun _ ->
      assert_that (R.spin_checks mod 2) (int 0) );
  ]

let policy_tests =
  [
    ( "a box renews the Repel" >:: fun _ ->
      assert_that (after ~steps:3 Box) (equal_to R.Renew_repel) );
    ( "a box past the Repel's steps still renews it" >:: fun _ ->
      assert_that (after ~steps:400 Box) (equal_to R.Renew_repel) );
    ( "no box within a Max Repel's steps goes on" >:: fun _ ->
      assert_that (after ~steps:250 Clear) (equal_to R.Go_on) );
    ( "no box well past a Max Repel's steps flies back" >:: fun _ ->
      assert_that (after ~steps:300 Clear) (equal_to R.Fly_back) );
    ( "the longest Repel sets the limit" >:: fun _ ->
      assert_that
        (R.lost_after [ "repel"; "max-repel" ])
        (equal_to (R.lost_after [ "max-repel" ])) );
    ( "a Super Repel's limit is past its 200 steps" >:: fun _ ->
      assert_that
        (R.lost_after [ "super-repel" ])
        (is_some_and (gt (module Int_ord) 200)) );
    ( "no Repel: never lost by steps" >:: fun _ ->
      assert_that
        (R.after_step ~lost_after:(R.lost_after []) ~steps:5000 Clear)
        (equal_to R.Go_on) );
    ( "an unknown item has no steps" >:: fun _ ->
      assert_that (R.repel_steps "potion") is_none );
  ]

let arrival_tests =
  [
    ( "no box after the walk: arrived" >:: fun _ ->
      assert_that (R.after_arrival ~tries:0 Clear) (equal_to R.Arrived) );
    ( "a box after the walk: Fly again" >:: fun _ ->
      assert_that (R.after_arrival ~tries:0 Box) (equal_to R.Fly_again) );
    ( "the third short walk gives up" >:: fun _ ->
      assert_that (R.after_arrival ~tries:2 Box) (equal_to R.Give_up) );
  ]

let () =
  run_test_tt_main
    ("roamer_round" >::: spin_tests @ policy_tests @ arrival_tests)
