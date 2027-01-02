(* The leg a walk is on (Sv_ways.Legs_walked), rule by rule: made-up pictures,
   five a second. So an end holds from the fifth picture that shows it. *)
open OUnit2
open Matchers
open Sv_rules.Route_legs
open Made_up_legs
module Walked = Sv_ways.Legs_walked

let bare = { nothing with ground = Some Bare }
let grass = { nothing with ground = Some Grass }
let name t = Walked.leg t |> Option.map (fun (leg : leg) -> leg.name)

(* The name of the leg after these pictures. *)
let after ?(step_ms = 200.) legs pictures =
  watch Walked.look ~step_ms (Walked.start legs) pictures |> name

let is name = is_some_and (equal_to ~printer:Fun.id name)
let last = leg ~name:"last" (Scene Dialog)

let river =
  [
    leg ~name:"slope" (On_ground { ground = Bare; after = Some Grass });
    leg ~name:"river" (On_ground { ground = Grass; after = Some Bare });
    last;
  ]

let test_ground_has_to_hold _ =
  assert_that (after river []) (is "slope");
  assert_that (after river [ (1, grass); (4, bare) ]) (is "slope");
  assert_that (after river [ (1, grass); (5, bare) ]) (is "river");
  assert_that
    (after river [ (1, grass); (4, bare); (1, grass); (4, bare) ])
    (is "slope")

let test_an_unclear_picture_does_not_start_it_over _ =
  assert_that
    (after river [ (1, grass); (2, bare); (1, nothing); (2, bare) ])
    (is "river");
  assert_that
    (after river [ (1, grass); (2, bare); (3, nothing); (4, bare) ])
    (is "slope")

let test_pictures_far_apart_do_not_hold _ =
  assert_that (after ~step_ms:600. river [ (1, grass); (3, bare) ]) (is "river");
  assert_that (after ~step_ms:650. river [ (1, grass); (9, bare) ]) (is "slope")

let test_the_ground_it_comes_after_is_run_on_first _ =
  assert_that (after river [ (20, bare) ]) (is "slope");
  assert_that (after river [ (20, nothing); (20, bare) ]) (is "slope");
  assert_that
    (after
       [ leg (On_ground { ground = Bare; after = None }); last ]
       [ (5, bare) ])
    (is "last")

(* Bare ground, with this much grass just ahead and one way of this kind, seen
   this many seconds of running far. *)
let bare_with ?(at = 2.) ?(age_ms = 0.) grass found =
  let way = { Sv_ground_shape.Ways_ahead.turn = 0.; found; at } in
  let near : Shown.near =
    { at_ms = -.age_ms; camera = 0.; ways = [ way ]; grass }
  in
  { bare with near = Some near }

let test_bare_ground_is_run_onto _ =
  let slope_then pictures = after river ((1, grass) :: pictures) in
  assert_that (slope_then [ (5, bare_with 0. Clear) ]) (is "river");
  assert_that (slope_then [ (5, bare_with ~at:1.2 0. Clear) ]) (is "river");
  assert_that (slope_then [ (9, bare_with ~at:1.1 0. Clear) ]) (is "slope");
  assert_that (slope_then [ (9, bare_with 0. Blocked) ]) (is "slope");
  assert_that (slope_then [ (9, bare_with 0.15 Clear) ]) (is "slope");
  assert_that (slope_then [ (9, bare_with 0. Unseen) ]) (is "slope");
  (* Running freely on bare ground with all ways unseen (e.g. a riverbed)
     still counts as running onto bare ground; standing still or blocked does
     not. *)
  assert_that
    (slope_then [ (5, { (bare_with 0. Unseen) with gained = Some 12. }) ])
    (is "river");
  assert_that
    (slope_then [ (9, { (bare_with 0. Unseen) with gained = Some 5. }) ])
    (is "slope");
  assert_that
    (slope_then [ (9, { (bare_with 0. Blocked) with gained = Some 12. }) ])
    (is "slope")

(* Rocks on the bank leave more than one way in four clear. One the player stands
   against leaves only those past its side. *)
let test_enough_ways_are_clear _ =
  let ends ways =
    let near : Shown.near = { at_ms = 0.; camera = 0.; ways; grass = 0. } in
    after river [ (1, grass); (9, { bare with near = Some near }) ]
  in
  let way found at = { Sv_ground_shape.Ways_ahead.turn = 0.; found; at } in
  let clear = way Clear 2. in
  let of_25 n =
    List.init 25 (fun i -> if i < n then clear else way Blocked 0.8)
  in
  assert_that (ends (of_25 15)) (is "river");
  assert_that (ends (of_25 7)) (is "river");
  assert_that (ends (of_25 6)) (is "slope");
  assert_that (ends (way Clear 0.2 :: way Unseen 0. :: of_25 5)) (is "slope")

let test_ground_seen_long_before_says_nothing _ =
  let ends picture = after river [ (1, grass); (9, picture) ] in
  assert_that (ends (bare_with ~age_ms:600. 0. Clear)) (is "river");
  assert_that (ends (bare_with ~age_ms:601. 0. Clear)) (is "slope")

let test_only_grass_ahead_starts_bare_ground_over _ =
  let clear = bare_with 0. Clear in
  let broken_by it =
    after river [ (1, grass); (3, clear); (1, it); (3, clear) ]
  in
  assert_that (broken_by (bare_with 0. Unseen)) (is "river");
  assert_that (broken_by (bare_with 0. Blocked)) (is "river");
  assert_that (broken_by (bare_with 0.15 Clear)) (is "slope");
  assert_that (broken_by (bare_with ~age_ms:601. 0.15 Clear)) (is "river")

let test_grass_needs_no_ground_ahead _ =
  let still_grass = { (bare_with 0.15 Unseen) with ground = Some Grass } in
  assert_that
    (after river [ (1, grass); (6, bare); (5, still_grass) ])
    (is "last")

let test_each_leg_waits_for_its_own_end _ =
  assert_that (after river [ (1, grass); (9, bare) ]) (is "river");
  assert_that (after river [ (1, grass); (6, bare); (4, grass) ]) (is "river");
  assert_that (after river [ (1, grass); (6, bare); (5, grass) ]) (is "last")

let huts = shows [ sight "huts" (-5.) 5. ]
let to_huts = [ leg ~name:"tree" (In_sight "huts"); last ]

let test_a_landmark_in_sight _ =
  assert_that (after to_huts [ (4, huts) ]) (is "tree");
  assert_that (after to_huts [ (5, huts) ]) (is "last");
  assert_that (after to_huts [ (20, shows [ sight "tree" 0. 5. ]) ]) (is "tree")

let test_a_landmark_missed_in_some_pictures _ =
  let now_and_then =
    List.concat (List.init 3 (fun _ -> [ (1, huts); (1, nothing) ]))
  in
  assert_that (after to_huts now_and_then) (is "last");
  assert_that (after to_huts [ (2, huts); (3, nothing); (4, huts) ]) (is "tree")

let past_tree on =
  [
    leg ~name:"tree" ~toward:(Pass { landmark = "tree"; on }) (Passed "tree");
    last;
  ]

let tree left right = shows [ sight "tree" left right ]

let test_a_landmark_passed_on_its_side _ =
  let right = tree 10. 30. and left = tree (-30.) (-10.) in
  assert_that (after (past_tree Right) [ (1, right); (4, nothing) ]) (is "tree");
  assert_that (after (past_tree Right) [ (1, right); (5, nothing) ]) (is "last");
  assert_that (after (past_tree Left) [ (1, left); (5, nothing) ]) (is "last");
  assert_that (after (past_tree Right) [ (1, left); (9, nothing) ]) (is "tree");
  assert_that (after (past_tree Left) [ (1, right); (9, nothing) ]) (is "tree")

let test_a_landmark_passed_with_another_in_view _ =
  assert_that
    (after (past_tree Right) [ (1, tree 10. 30.); (5, huts) ])
    (is "last")

(* The first tree is passed, though it was last seen in the middle. *)
let test_another_of_its_kind_is_not_it _ =
  let seen on first other = after (past_tree on) [ (1, first); (5, other) ] in
  let ahead = tree (-10.) 10. in
  assert_that (seen Right ahead (tree (-30.) (-16.))) (is "last");
  assert_that (seen Right ahead (tree (-30.) (-14.))) (is "tree");
  assert_that (seen Left ahead (tree 16. 30.)) (is "last");
  assert_that (seen Left ahead (tree 14. 30.)) (is "tree");
  (* Clear of it on the side it is passed on: the same one, further on. *)
  assert_that (seen Right ahead (tree 16. 30.)) (is "tree");
  assert_that (seen Left ahead (tree (-30.) (-16.))) (is "tree");
  (* Only seen well to the wrong side: shifting further wrong is not passed. *)
  assert_that (seen Right (tree (-32.) (-23.)) (tree (-54.) (-48.))) (is "tree");
  assert_that (seen Left (tree 23. 32.) (tree 48. 54.)) (is "tree")

(* A camera that has turned away does not show whether it is still there. *)
let test_another_seen_with_the_camera_turned _ =
  let ahead = tree (-10.) 10. in
  let seen_from on other camera =
    after (past_tree on) [ (1, ahead); (9, { other with camera }) ]
  in
  let to_the_left = seen_from Right (tree (-100.) (-80.)) in
  assert_that (to_the_left (-90.)) (is "tree");
  assert_that (to_the_left (-39.)) (is "tree");
  assert_that (to_the_left (-36.)) (is "last");
  let to_the_right = seen_from Left (tree 80. 100.) in
  assert_that (to_the_right 90.) (is "tree");
  assert_that (to_the_right 39.) (is "tree");
  assert_that (to_the_right 36.) (is "last")

let test_another_seen_for_a_moment _ =
  let ahead = tree (-10.) 10. and other = tree (-40.) (-30.) in
  assert_that
    (after (past_tree Right) [ (1, ahead); (4, other); (1, ahead); (4, other) ])
    (is "tree");
  (* One that is lost straight ahead is not passed, whatever was seen since. *)
  assert_that
    (after (past_tree Right) [ (1, ahead); (2, other); (9, nothing) ])
    (is "tree")

(* With no picture for 10 s between the two lists. *)
let after_a_battle legs before since =
  let look_later t (look : Shown.t) =
    Walked.look t { look with at_ms = look.at_ms +. 10_000. }
  in
  let set_off = watch Walked.look ~step_ms:200. (Walked.start legs) before in
  watch look_later ~step_ms:200. set_off since
  |> Walked.leg
  |> Option.map (fun (leg : leg) -> leg.name)

(* The player may be set down on the landmark's other side. *)
let test_a_battle_beside_it _ =
  let ahead = tree (-10.) 10. and across = tree (-40.) (-30.) in
  let fought = after_a_battle (past_tree Right) in
  assert_that (fought [ (2, ahead) ] [ (9, across) ]) (is "tree");
  assert_that
    (fought [ (2, ahead) ] [ (1, across); (1, tree 10. 30.); (5, nothing) ])
    (is "last");
  assert_that
    (fought [ (2, ahead) ] [ (1, across); (5, tree (-60.) (-50.)) ])
    (is "last");
  (* Passed before the battle, it need not be seen again. *)
  assert_that (fought [ (2, tree 10. 30.) ] [ (5, nothing) ]) (is "last")

(* Its own way across the picture, a few degrees at a time, does not make it
   another. *)
let test_followed_as_it_moves _ =
  let moving =
    List.init 12 (fun i ->
        let left = 10. -. (4. *. float i) in
        (1, tree left (left +. 3.)))
  in
  assert_that (after (past_tree Right) moving) (is "tree")

let test_another_across_the_cut _ =
  let seen left right =
    let look left right = { (tree left right) with camera = -170. } in
    after (past_tree Right) [ (1, look (-175.) (-165.)); (5, look left right) ]
  in
  assert_that (seen 160. 170.) (is "last");
  assert_that (seen 165. (-179.)) (is "tree")

let test_a_leg_starts_afresh _ =
  let past name =
    leg ~name ~toward:(Pass { landmark = "tree"; on = Right }) (Passed "tree")
  in
  assert_that
    (after
       [ past "first"; past "second"; last ]
       [ (1, tree 10. 30.); (20, nothing) ])
    (is "second");
  let to_grass name =
    leg ~name (On_ground { ground = Grass; after = Some Bare })
  in
  assert_that
    (after
       [ to_grass "first"; to_grass "second"; last ]
       [ (1, bare); (20, grass) ])
    (is "second")

let test_a_landmark_lost_ahead_is_not_passed _ =
  assert_that (after (past_tree Right) [ (20, nothing) ]) (is "tree");
  assert_that
    (after (past_tree Right)
       [ (1, tree 10. 30.); (1, tree 0. 20.); (9, nothing) ])
    (is "tree")

(* A rock hides the tree, and the camera has turned to where the tree was. *)
let test_a_landmark_hidden_by_a_rock_is_not_passed _ =
  let lost_with_the_camera camera =
    after (past_tree Right) [ (1, tree 33. 41.); (9, { nothing with camera }) ]
  in
  assert_that (lost_with_the_camera 25.) (is "tree");
  assert_that (lost_with_the_camera 0.) (is "last")

(* The side is told from where the camera looks, across the circle's cut. *)
let test_a_side_from_where_the_camera_looks _ =
  let turned = { (tree (-175.) (-165.)) with camera = 170. } in
  assert_that
    (after (past_tree Right)
       [ (1, turned); (5, { nothing with camera = 170. }) ])
    (is "last")

(* Turning the camera away from a landmark on the right scrolls it off-screen
   without walking past it (Walk 52 Leg 3 ended in 1.4 s on a left turn),
   whereas a small camera drift while a landmark already at the right edge
   leaves view must still count as passed (sim seed 10/18). *)
let test_camera_turning_away_does_not_pass _ =
  let seen_right = { (tree 60. 70.) with camera = 44. } in
  assert_that
    (after (past_tree Right)
       [ (1, seen_right); (9, { nothing with camera = 20. }) ])
    (is "tree");
  assert_that
    (after (past_tree Right)
       [ (1, seen_right); (5, { nothing with camera = 44. }) ])
    (is "last");
  let near_edge = { (tree (-15.) 2.) with camera = -35. } in
  assert_that
    (after (past_tree Right)
       [ (1, near_edge); (5, { nothing with camera = -44. }) ])
    (is "last");
  let approached = { (tree 35. 45.) with camera = 40. } in
  assert_that
    (after (past_tree Right)
       [ (1, approached); (1, seen_right); (5, { nothing with camera = 15. }) ])
    (is "last")

let test_a_scene_is_not_ended_by_pictures _ =
  assert_that
    (after [ last ] [ (20, grass); (20, bare); (20, huts) ])
    (is "last")

let test_none_after_the_last_end _ =
  assert_that (after [ leg (In_sight "huts") ] [ (5, huts) ]) is_none;
  assert_that (after [ leg (In_sight "huts") ] [ (9, huts) ]) is_none

(* Two legs that may have begun on the ground they end on. *)
let may_end_early =
  let on name ground = leg ~name (On_ground { ground; after = None }) in
  [ on "down" Bare; on "over" Grass; last ]

let back_from legs pictures by =
  Walked.back (watch Walked.look (Walked.start legs) ~step_ms:200. pictures) ~by
  |> name

let test_back _ =
  let on_last = [ (5, bare); (5, grass) ] in
  let back = back_from may_end_early in
  assert_that (back on_last 0) (is "last");
  assert_that (back on_last 1) (is "over");
  assert_that (back on_last 2) (is "down");
  assert_that (back on_last 9) (is "down");
  assert_that (back [] 1) (is "down")

let test_never_back_over_a_change_of_ground _ =
  let over_the_river = [ (1, grass); (6, bare); (5, grass) ] in
  assert_that (back_from river over_the_river 1) (is "last");
  assert_that (back_from river over_the_river 9) (is "last");
  let then_the_tree = List.filteri (fun i _ -> i < 2) river @ past_tree Right in
  let past = over_the_river @ [ (1, tree 10. 30.); (5, nothing) ] in
  assert_that (back_from then_the_tree past 0) (is "last");
  assert_that (back_from then_the_tree past 1) (is "tree");
  assert_that (back_from then_the_tree past 3) (is "tree")

let test_on_again_after_going_back _ =
  let watch = watch Walked.look ~step_ms:200. in
  let past = List.nth (past_tree Right) 0 in
  let legs = [ past; leg ~name:"on" (In_sight "huts"); last ] in
  let passed = [ (1, tree 10. 30.); (5, nothing) ] in
  let again = Walked.back (watch (Walked.start legs) passed) ~by:1 in
  assert_that (name (watch again [ (9, nothing) ])) (is "tree");
  assert_that (name (watch again passed)) (is "on")

let test_passed_camera_remembers_last_sight _ =
  let first = { (tree 10. 30.) with camera = 12. } in
  let second = { (tree (-25.) (-15.)) with camera = -10. } in
  let t =
    watch Walked.look ~step_ms:200.
      (Walked.start (past_tree Right))
      [ (1, first); (2, second) ]
  in
  assert_that (Walked.passed_camera t) (is_some_and (float_equal 12.))

let () =
  run_test_tt_main
    ("legs walked"
    >::: [
           "ground has to hold" >:: test_ground_has_to_hold;
           "an unclear picture does not start it over"
           >:: test_an_unclear_picture_does_not_start_it_over;
           "pictures far apart do not hold"
           >:: test_pictures_far_apart_do_not_hold;
           "the ground it comes after is run on first"
           >:: test_the_ground_it_comes_after_is_run_on_first;
           "bare ground is run onto" >:: test_bare_ground_is_run_onto;
           "enough ways are clear" >:: test_enough_ways_are_clear;
           "ground seen long before says nothing"
           >:: test_ground_seen_long_before_says_nothing;
           "only grass ahead starts bare ground over"
           >:: test_only_grass_ahead_starts_bare_ground_over;
           "grass needs no ground ahead" >:: test_grass_needs_no_ground_ahead;
           "each leg waits for its own end"
           >:: test_each_leg_waits_for_its_own_end;
           "a landmark in sight" >:: test_a_landmark_in_sight;
           "a landmark missed in some pictures"
           >:: test_a_landmark_missed_in_some_pictures;
           "a landmark passed on its side"
           >:: test_a_landmark_passed_on_its_side;
           "a landmark passed with another in view"
           >:: test_a_landmark_passed_with_another_in_view;
           "a leg starts afresh" >:: test_a_leg_starts_afresh;
           "another of its kind is not it"
           >:: test_another_of_its_kind_is_not_it;
           "another seen for a moment" >:: test_another_seen_for_a_moment;
           "another seen with the camera turned"
           >:: test_another_seen_with_the_camera_turned;
           "a battle beside it" >:: test_a_battle_beside_it;
           "followed as it moves" >:: test_followed_as_it_moves;
           "another across the cut" >:: test_another_across_the_cut;
           "a landmark lost ahead is not passed"
           >:: test_a_landmark_lost_ahead_is_not_passed;
           "a landmark hidden by a rock is not passed"
           >:: test_a_landmark_hidden_by_a_rock_is_not_passed;
           "a side from where the camera looks"
           >:: test_a_side_from_where_the_camera_looks;
           "camera turning away does not pass landmark"
           >:: test_camera_turning_away_does_not_pass;
           "a scene is not ended by pictures"
           >:: test_a_scene_is_not_ended_by_pictures;
           "none after the last end" >:: test_none_after_the_last_end;
           "back by so many legs" >:: test_back;
           "never back over a change of ground"
           >:: test_never_back_over_a_change_of_ground;
           "on again after going back" >:: test_on_again_after_going_back;
           "passed camera remembers last sight"
           >:: test_passed_camera_remembers_last_sight;
         ])
