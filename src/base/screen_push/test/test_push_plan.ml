(* Unit tests for Screen_push: the nearest point, and Push_plan's moves turned
   with the goal heading. *)

open OUnit2
open Matchers
module P = Screen_push.Screen_point
module Plan = Screen_push.Push_plan

let test_nearest _ =
  let pts =
    [ ("far", { P.x = 0.; y = 0. }); ("near", { P.x = 90.; y = 90. }) ]
  in
  assert_that
    (Option.map fst (P.nearest ~centre:snd { x = 100.; y = 100. } pts))
    (equal_to (Some "near"));
  assert_that (P.nearest ~centre:snd { x = 0.; y = 0. } []) is_none

let plan : Plan.t =
  {
    clearance_px = 90.;
    sidestep_back_px = 30.;
    sidestep_side_px = 90.;
    approach_inclusive = false;
    behind_slack_px = 40.;
    aligned_px = 45.;
    far_px = 250.;
    ms_per_px = 2.5;
    shortest_ms = 250;
    longest_ms = 1200;
    sidestep_ms = 500;
    push_ms = 1200;
    settle_ms = 150;
    push_settle_ms = 300;
    sidestep_to = Away;
    approach = Straight;
  }

let move heading_deg (player : P.t) (centre : P.t) =
  let m = Plan.next plan ~heading_deg ~player { centre; radius = 40. } in
  (Plan.kind_name m.kind, m.heading_deg)

let moves = equal_to ~printer:(fun (k, h) -> Printf.sprintf "%s %.0f" k h)

let test_turns_with_the_goal _ =
  (* The same place relative to the target, seen along each goal: push, or
     step back behind it. *)
  let c = { P.x = 500.; y = 500. } in
  assert_that (move 0. { x = 500.; y = 630. } c) (moves ("push", 0.));
  assert_that (move 90. { x = 370.; y = 500. } c) (moves ("push", 90.));
  assert_that (move 270. { x = 630.; y = 500. } c) (moves ("push", 270.));
  assert_that (move 90. { x = 430.; y = 640. } c) (moves ("behind", 270.));
  assert_that (move 180. { x = 500.; y = 560. } c) (moves ("sidestep", 270.))

let () =
  run_test_tt_main
    ("push_plan"
    >::: [
           "nearest" >:: test_nearest;
           "turns with the goal" >:: test_turns_with_the_goal;
         ])
