(* Sv_avoid.Charge: when a Pokémon running at the player reaches a walk. It runs
   at 0.9 of the player's speed; 0.35 apart is a battle. *)
open OUnit2
open Matchers
module Charge = Sv_avoid.Charge

let straight deg ~after:_ = deg

let runner ?(held = 0.) ?(turn = straight) (ahead, side) : Charge.runner =
  { from = { ahead; side }; held; turn }

let reached_after want = float_equal ~epsilon:0.01 want
let never = equal_to ~printer:string_of_float Float.infinity

let run_at_from_ahead _ =
  assert_that (Charge.contact_s (runner (1., 0.)) 0.) (reached_after 0.35);
  assert_that (Charge.contact_s (runner (4., 0.)) 0.) (reached_after 1.95)

let too_slow_from_behind _ =
  assert_that (Charge.contact_s (runner (-0.4, 0.)) 0.) never

(* It gives up after 2 s. *)
let too_far_ahead _ =
  assert_that (Charge.contact_s (runner (4.2, 0.)) 0.) never;
  assert_that
    (Charge.clears (runner (4.5, 0.)) 0.)
    (equal_to ~printer:string_of_bool true)

(* The turn asked for begins 0.3 s after the mark, and is made as its way has
   it: this one 0.4 s later still. *)
let a_turn_begins_late _ =
  let place = (1.2, -0.3) in
  let later deg ~after = if after < 0.4 then 0. else deg in
  assert_that (Charge.contact_s (runner place) 45.) (reached_after 0.65);
  assert_that
    (Charge.contact_s (runner ~turn:later (0.7, -0.8)) 45.)
    (reached_after 0.6);
  assert_that (Charge.contact_s (runner ~held:45. place) 45.) never

let () =
  run_test_tt_main
    ("Sv_avoid.Charge"
    >::: [
           "run at from ahead" >:: run_at_from_ahead;
           "too slow from behind" >:: too_slow_from_behind;
           "too far ahead" >:: too_far_ahead;
           "a turn begins late" >:: a_turn_begins_late;
         ])
