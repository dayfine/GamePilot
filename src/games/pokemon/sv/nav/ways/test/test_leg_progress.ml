(* The leg a walk is on (Sv_ways.Leg_progress), rule by rule: made-up pictures,
   five a second. *)
open OUnit2
open Matchers
open Sv_rules.Described_route
module Progress = Sv_ways.Leg_progress

let leg ?(headings_deg = [ 0. ]) name until =
  {
    name;
    note = None;
    headings_deg;
    keep = None;
    slope = None;
    drop = [];
    confirm = [];
    until;
  }

let step_ms = 200.

type stretch = {
  pictures : int;
  heading : float;
  ground : ground option;
  shows : string list;
}
(* So many pictures alike. *)

let on ?(heading = 0.) ?(shows = []) ground pictures =
  { pictures; heading; ground; shows }

let bare = on (Some Bare)
let grass = on (Some Grass)
let unclear = on None

(* The name of the leg after these pictures. *)
let after ?(step_ms = step_ms) legs stretches =
  let add (t, at_ms) { pictures; heading; ground; shows } =
    List.fold_left
      (fun (t, at_ms) () ->
        (Progress.look t { at_ms; heading; ground; shows }, at_ms +. step_ms))
      (t, at_ms)
      (List.init pictures ignore)
  in
  let t, _ = List.fold_left add (Progress.start legs, 0.) stretches in
  Option.map (fun (leg : leg) -> leg.name) (Progress.leg t)

let is name = is_some_and (equal_to name)

let slope =
  [ leg "slope" (Until_ground Bare); leg "river" (Until_ground Grass) ]

let test_ground_has_to_hold _ =
  assert_that (after slope []) (is "slope");
  assert_that (after slope [ grass 10; bare 7 ]) (is "slope");
  assert_that (after slope [ grass 10; bare 8 ]) (is "river");
  assert_that (after slope [ grass 10; bare 7; grass 1; bare 7 ]) (is "slope");
  assert_that (after slope [ grass 10; bare 7; unclear 1; bare 7 ]) (is "slope")

let test_the_other_ground_comes_first _ =
  assert_that (after slope [ bare 50 ]) (is "slope");
  (* The first picture has none before it, so it adds no running. *)
  assert_that (after slope [ grass 8; bare 50 ]) (is "slope");
  assert_that (after slope [ grass 9; bare 8 ]) (is "river");
  assert_that (after slope [ unclear 50; bare 50 ]) (is "slope");
  assert_that (after slope [ grass 5; bare 3; grass 4; bare 8 ]) (is "river")

let test_the_ground_that_ended_a_leg_counts _ =
  assert_that (after slope [ grass 10; bare 8; grass 7 ]) (is "river");
  assert_that (after slope [ grass 10; bare 8; grass 8 ]) is_none;
  assert_that (after slope [ grass 10; bare 8; grass 8; bare 50 ]) is_none

let bend headings_deg =
  [
    leg ~headings_deg "bend" (Until_heading (-35.)); leg "lawn" (Until_sight "");
  ]

let run heading = on ~heading None

let test_one_end_does_not_end_two_legs _ =
  let twice = [ leg "a" (Until_ground Bare); leg "b" (Until_ground Bare) ] in
  assert_that (after twice [ grass 10; bare 50 ]) (is "b");
  assert_that (after twice [ grass 10; bare 8; grass 8; bare 8 ]) is_none;
  let turned =
    [
      leg ~headings_deg:[ 0.; 90. ] "turn" (Until_heading 90.);
      leg "slope" (Until_ground Bare);
    ]
  in
  let east = on ~heading:90. (Some Bare) in
  assert_that (after turned [ bare 10; east 50 ]) (is "slope")

let test_a_heading_nearer_the_end's _ =
  let bend = bend [ 80.; 15.; -35. ] in
  assert_that (after bend [ run 15. 10; run (-9.) 50 ]) (is "bend");
  assert_that (after bend [ run 15. 10; run (-11.) 7 ]) (is "bend");
  assert_that (after bend [ run 15. 10; run (-11.) 8 ]) (is "lawn");
  assert_that (after bend [ run (-35.) 50 ]) (is "bend");
  assert_that (after bend [ run 15. 10; run 325. 8 ]) (is "lawn")

let test_a_heading_like_the_end's_is_no_other _ =
  let bend = bend [ 15.; -33.; -35. ] in
  assert_that (after bend [ run 15. 10; run (-11.) 8 ]) (is "lawn")

let test_a_leg_with_no_other_heading _ =
  let straight = bend [ -35. ] in
  assert_that (after straight [ run (-29.) 10; run (-31.) 7 ]) (is "bend");
  assert_that (after straight [ run (-29.) 10; run (-31.) 8 ]) (is "lawn");
  assert_that (after straight [ run (-29.) 10; run (-41.) 50 ]) (is "bend")

let huts shows = on ~shows None

let test_landmarks_and_sights _ =
  let legs = [ leg "a" (Until_landmark "huts"); leg "b" (Until_sight "box") ] in
  assert_that (after legs [ huts [ "tree"; "huts" ] 8 ]) (is "a");
  assert_that (after legs [ huts [ "tree"; "huts" ] 9 ]) (is "b");
  assert_that (after legs [ huts [ "box" ] 50 ]) (is "a");
  assert_that (after legs [ huts [ "huts" ] 50 ]) (is "b");
  assert_that (after legs [ huts [ "huts" ] 9; huts [ "box" ] 1 ]) is_none

let test_a_gap_counts_for_little _ =
  let after = after ~step_ms:5000. slope in
  assert_that (after [ grass 4; bare 2 ]) (is "slope");
  assert_that (after [ grass 4; bare 3 ]) (is "river");
  assert_that (after [ grass 3; bare 50 ]) (is "slope")

let () =
  run_test_tt_main
    ("leg_progress"
    >::: [
           "ground has to hold" >:: test_ground_has_to_hold;
           "the other ground comes first" >:: test_the_other_ground_comes_first;
           "the ground that ended a leg counts"
           >:: test_the_ground_that_ended_a_leg_counts;
           "one end does not end two legs"
           >:: test_one_end_does_not_end_two_legs;
           "a heading nearer the end's" >:: test_a_heading_nearer_the_end's;
           "a heading like the end's is no other"
           >:: test_a_heading_like_the_end's_is_no_other;
           "a leg with no other heading" >:: test_a_leg_with_no_other_heading;
           "landmarks and sights" >:: test_landmarks_and_sights;
           "a gap counts for little" >:: test_a_gap_counts_for_little;
         ])
