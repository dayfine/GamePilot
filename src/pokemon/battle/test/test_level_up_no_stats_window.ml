(* Level_up in a context that shows no stats window: no member is known to
   have levelled, so its evolution scenes go to the members in slot order, one
   each.

   [game] (Level_up_fake) is the fake console: it answers [next] from the
   scripted looks and each evolution scene with the next of [scenes]. [pair]
   is two members, slots 1 and 2, both let evolve. *)

open OUnit2
open Matchers
open Pokemon_battle
open Pokemon_level_up_fake
open Level_up_fake

type evolution = Level_up.evolution = No_evolution | Evolved | Cancelled
[@@deriving show]

let pair : Level_up.member list =
  [
    { slot = 1; species = "gastly"; nickname = None };
    { slot = 2; species = "mankey"; nickname = None };
  ]

let run ?(scenes = []) looks =
  Level_up.run
    (fake_game_steps (game ~scenes looks))
    (Level_up_policy.for_everyone (policy ~evolve:true ()))
    ~members:pair

let evolution_of slot (outcomes : Level_up.outcome list) =
  (List.find (fun (o : Level_up.outcome) -> o.member.slot = slot) outcomes)
    .evolution

let slot_evolution slot expected =
  is_ok_and_holds (fun outcomes ->
      assert_that
        (evolution_of slot outcomes)
        (equal_to ~printer:show_evolution expected))

let test_one_scene_is_slot_1s _ =
  let result = run [ evolving; Back ] in
  assert_that result (slot_evolution 1 Evolved);
  assert_that result (slot_evolution 2 No_evolution)

let test_two_scenes_in_slot_order _ =
  let result = run ~scenes:[ Ended; Ended ] [ evolving; evolving; Back ] in
  assert_that result (slot_evolution 1 Evolved);
  assert_that result (slot_evolution 2 Evolved)

let () =
  run_test_tt_main
    ("Level_up with no stats window"
    >::: [
           "one scene goes to slot 1" >:: test_one_scene_is_slot_1s;
           "two scenes go to slots 1 and 2" >:: test_two_scenes_in_slot_order;
         ])
