(* Which places read in point maps are believed (Sv_nav.Place_check). The
   readings are made up: each is a place and a camera hit with the counts and
   spread a case is about, [sure] unless it says otherwise. *)
open OUnit2
open Matchers
module Check = Sv_nav.Place_check

type pose = Sv_nav.Goal_walk.pose = { x : float; y : float; heading : float }
[@@deriving test_matcher, show]

let believed =
  matching ~msg:"not believed" (function
    | Check.Believed place -> Some place
    | Unexpected _ | Unconfirmed _ | Unread _ -> None)

let unexpected =
  matching ~msg:"not unexpected" (function
    | Check.Unexpected place -> Some place
    | Believed _ | Unconfirmed _ | Unread _ -> None)

let unconfirmed =
  matching ~msg:"not unconfirmed" (function
    | Check.Unconfirmed place -> Some place
    | Believed _ | Unexpected _ | Unread _ -> None)

let unread why = equal_to (Check.Unread why)
let near = float_equal ~epsilon:1e-6
let at x y heading = match_pose ~x:(near x) ~y:(near y) ~heading:(near heading)
let pose x y heading = { x; y; heading }

let spread along_ground angle : Wire.Camera_place.camera =
  { x = along_ground; y = 0.; z = along_ground; yaw = angle; tilt = angle }

let sure : Wire.Camera_place.hit =
  {
    camera = { x = 0.; y = 0.; z = 0.; yaw = 0.; tilt = 0. };
    inliers = 100;
    matched = 50;
    rival = 5;
    roll = 0.;
    sd = spread 0.01 0.1;
  }

let read ?(hit = sure) x y heading = { Check.place = pose x y heading; hit }

(* Two maps that agree on (4, 7) at 30 degrees, the second with this hit. *)
let two_maps hit = [ read 4. 7. 30.; read ~hit 4. 7. 30. ]
let walking = Check.Walking (pose 4. 7. 30.)

let test_two_maps_where_expected _ =
  assert_that
    (Check.judge walking [ read 4. 7. 29.; read 4.2 7. 31. ])
    (believed (at 4.1 7. 30.))

let test_one_map_is_not_enough _ =
  assert_that (Check.judge walking [ read 4. 7. 30. ]) (unread Few_clear_maps);
  assert_that (Check.judge walking []) (unread Few_clear_maps)

let test_maps_too_far_apart _ =
  assert_that
    (Check.judge walking [ read 4. 7. 30.; read 4.51 7. 30. ])
    (unread Maps_disagree)

let test_maps_that_look_different_ways _ =
  assert_that
    (Check.judge walking [ read 4. 7. 27.; read 4. 7. 34. ])
    (unread Maps_disagree)

let test_the_maps_that_agree_outvote_another _ =
  assert_that
    (Check.judge
       (Walking (pose 0. 1. 3.))
       [ read 5. 5. 0.; read 0. 1. 2.; read 0.2 1. 4. ])
    (believed (at 0.1 1. 3.))

let test_two_pairs_of_maps_that_disagree _ =
  let here = [ read 4. 7. 30.; read 4. 7. 30. ] in
  let there = [ read 6. 7. 30.; read 6. 7. 30. ] in
  assert_that (Check.judge walking (here @ there)) (unread Maps_disagree);
  assert_that (Check.judge walking (there @ here)) (unread Maps_disagree)

let test_few_points _ =
  assert_that
    (Check.judge walking (two_maps { sure with inliers = 25 }))
    (believed (at 4. 7. 30.));
  assert_that
    (Check.judge walking (two_maps { sure with inliers = 24 }))
    (unread Few_clear_maps)

let faint = { sure with inliers = 15 }

let test_three_faint_maps_that_agree _ =
  let three hit = read ~hit 4. 7. 30. :: two_maps faint in
  assert_that (Check.judge walking (three faint)) (believed (at 4. 7. 30.));
  assert_that
    (Check.judge walking (three { faint with inliers = 14 }))
    (unread Few_clear_maps);
  assert_that
    (Check.judge walking (read ~hit:faint 4. 8. 30. :: two_maps faint))
    (unread Few_clear_maps);
  assert_that (Check.tilt (three faint)) (equal_to (Some 0.))

(* Clear maps go first, whatever more faint ones say. *)
let test_clear_maps_outvote_faint_ones _ =
  let elsewhere = List.init 3 (fun _ -> read ~hit:faint 6. 7. 30.) in
  assert_that
    (Check.judge walking (elsewhere @ two_maps sure))
    (believed (at 4. 7. 30.))

(* 31 of 50 first matches is too many, whatever the 100 points found later. *)
let test_a_strong_rival _ =
  assert_that
    (Check.judge walking (two_maps { sure with rival = 30 }))
    (believed (at 4. 7. 30.));
  assert_that
    (Check.judge walking (two_maps { sure with rival = 31 }))
    (unread Few_clear_maps)

let test_a_wide_spread _ =
  assert_that
    (Check.judge walking (two_maps { sure with sd = spread 0.26 0.1 }))
    (unread Few_clear_maps);
  assert_that
    (Check.judge walking (two_maps { sure with sd = spread 0.01 1.6 }))
    (unread Few_clear_maps)

let test_a_tiny_spread_does_not_vouch _ =
  let hit = { sure with sd = spread 1e-6 1e-6 } in
  assert_that
    (Check.judge walking [ read ~hit 4. 7. 30.; read ~hit 6. 7. 30. ])
    (unread Maps_disagree);
  assert_that
    (Check.judge walking [ read ~hit 6. 7. 30.; read ~hit 6. 7. 30. ])
    (unexpected (at 6. 7. 30.))

let test_not_where_the_walk_expects _ =
  let from due = Check.judge (Walking due) [ read 4. 7. 30.; read 4. 7. 30. ] in
  assert_that (from (pose 4.69 7. 30.)) (believed (at 4. 7. 30.));
  assert_that (from (pose 4.71 7. 30.)) (unexpected (at 4. 7. 30.));
  assert_that (from (pose 4. 7. 35.9)) (believed (at 4. 7. 30.));
  assert_that (from (pose 4. 7. 36.1)) (unexpected (at 4. 7. 30.))

let test_lost_takes_two_readings _ =
  let readings = [ read 4. 7. 30.; read 4. 7. 30. ] in
  assert_that (Check.judge (Lost None) readings) (unconfirmed (at 4. 7. 30.));
  assert_that
    (Check.judge (Lost (Some (pose 4.3 7. 32.))) readings)
    (believed (at 4. 7. 30.));
  assert_that
    (Check.judge (Lost (Some (pose 6. 7. 30.))) readings)
    (unconfirmed (at 4. 7. 30.))

let test_headings_across_the_half_turn _ =
  assert_that
    (Check.judge
       (Walking (pose 0. 0. (-178.)))
       [ read 0. 0. 179.; read 0. 0. (-177.) ])
    (believed (at 0. 0. (-179.)))

let looks_down ?(sure = sure) tilt =
  read ~hit:{ sure with camera = { sure.camera with tilt } } 4. 7. 30.

let test_the_tilt_is_the_middle_of_the_clear_maps _ =
  let unclear = { sure with inliers = 3 } in
  assert_that
    (Check.tilt
       [
         looks_down 31.;
         looks_down 34.;
         looks_down 90.;
         looks_down ~sure:unclear 0.;
       ])
    (equal_to (Some 34.));
  assert_that (Check.tilt [ looks_down 31. ]) (equal_to None)

let () =
  run_test_tt_main
    ("place_check"
    >::: [
           "two maps where expected" >:: test_two_maps_where_expected;
           "one map is not enough" >:: test_one_map_is_not_enough;
           "maps too far apart" >:: test_maps_too_far_apart;
           "maps that look different ways"
           >:: test_maps_that_look_different_ways;
           "the maps that agree outvote another"
           >:: test_the_maps_that_agree_outvote_another;
           "two pairs of maps that disagree"
           >:: test_two_pairs_of_maps_that_disagree;
           "few points" >:: test_few_points;
           "three faint maps that agree" >:: test_three_faint_maps_that_agree;
           "clear maps outvote faint ones"
           >:: test_clear_maps_outvote_faint_ones;
           "a strong rival" >:: test_a_strong_rival;
           "a wide spread" >:: test_a_wide_spread;
           "a tiny spread does not vouch" >:: test_a_tiny_spread_does_not_vouch;
           "not where the walk expects" >:: test_not_where_the_walk_expects;
           "lost takes two readings" >:: test_lost_takes_two_readings;
           "headings across the half turn"
           >:: test_headings_across_the_half_turn;
           "the tilt is the middle of the clear maps"
           >:: test_the_tilt_is_the_middle_of_the_clear_maps;
         ])
