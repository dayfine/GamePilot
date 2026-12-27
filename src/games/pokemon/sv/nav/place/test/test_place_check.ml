(* Which place the point maps of a picture agree on (Sv_place.Place_check). The
   readings are made up: each is a place and a camera hit with the counts and
   spread a case is about, [sure] unless it says otherwise. *)
open OUnit2
open Matchers
module Check = Sv_place.Place_check

type pose = Sv_motion.Goal_walk.pose = { x : float; y : float; heading : float }
[@@deriving test_matcher, show]

let agreed = matching ~msg:"no place" Result.to_option

let unread (why : Check.unread) =
  matching ~msg:"a place"
    (function Ok _ -> None | Error why -> Some why)
    (equal_to why)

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

let test_two_maps_that_agree _ =
  assert_that
    (Check.judge [ read 4. 7. 29.; read 4.2 7. 31. ])
    (agreed (at 4.1 7. 30.))

let test_one_map_is_not_enough _ =
  assert_that (Check.judge [ read 4. 7. 30. ]) (unread Few_clear_maps);
  assert_that (Check.judge []) (unread Few_clear_maps)

let test_maps_too_far_apart _ =
  assert_that
    (Check.judge [ read 4. 7. 30.; read 4.51 7. 30. ])
    (unread Maps_disagree)

let test_maps_that_look_different_ways _ =
  assert_that
    (Check.judge [ read 4. 7. 27.; read 4. 7. 34. ])
    (unread Maps_disagree)

let test_the_maps_that_agree_outvote_another _ =
  assert_that
    (Check.judge [ read 5. 5. 0.; read 0. 1. 2.; read 0.2 1. 4. ])
    (agreed (at 0.1 1. 3.))

let test_two_pairs_of_maps_that_disagree _ =
  let here = [ read 4. 7. 30.; read 4. 7. 30. ] in
  let there = [ read 6. 7. 30.; read 6. 7. 30. ] in
  assert_that (Check.judge (here @ there)) (unread Maps_disagree);
  assert_that (Check.judge (there @ here)) (unread Maps_disagree)

let test_few_points _ =
  assert_that
    (Check.judge (two_maps { sure with inliers = 25 }))
    (agreed (at 4. 7. 30.));
  assert_that
    (Check.judge (two_maps { sure with inliers = 24 }))
    (unread Few_clear_maps)

let faint = { sure with inliers = 15 }

let test_three_faint_maps_that_agree _ =
  let three hit = read ~hit 4. 7. 30. :: two_maps faint in
  assert_that (Check.judge (three faint)) (agreed (at 4. 7. 30.));
  assert_that
    (Check.judge (three { faint with inliers = 14 }))
    (unread Few_clear_maps);
  assert_that
    (Check.judge (read ~hit:faint 4. 8. 30. :: two_maps faint))
    (unread Few_clear_maps)

(* Clear maps go first, whatever more faint ones say. *)
let test_clear_maps_outvote_faint_ones _ =
  let elsewhere = List.init 3 (fun _ -> read ~hit:faint 6. 7. 30.) in
  assert_that (Check.judge (elsewhere @ two_maps sure)) (agreed (at 4. 7. 30.))

(* 31 of 50 first matches is too many, whatever the 100 points found later. *)
let test_a_strong_rival _ =
  assert_that
    (Check.judge (two_maps { sure with rival = 30 }))
    (agreed (at 4. 7. 30.));
  assert_that
    (Check.judge (two_maps { sure with rival = 31 }))
    (unread Few_clear_maps)

let test_a_wide_spread _ =
  assert_that
    (Check.judge (two_maps { sure with sd = spread 0.26 0.1 }))
    (unread Few_clear_maps);
  assert_that
    (Check.judge (two_maps { sure with sd = spread 0.01 1.6 }))
    (unread Few_clear_maps)

(* Each of the four spreads on its own. *)
let test_any_spread_too_wide _ =
  let refused sd =
    assert_that
      (Check.judge (two_maps { sure with sd }))
      (unread Few_clear_maps)
  in
  let narrow = spread 0.01 0.1 in
  refused { narrow with x = 0.26 };
  refused { narrow with z = 0.26 };
  refused { narrow with yaw = 1.6 };
  refused { narrow with tilt = 1.6 }

let test_the_larger_group_wins _ =
  let here = List.init 4 (fun _ -> read 4. 7. 30.) in
  let there = List.init 3 (fun _ -> read 6. 7. 30.) in
  assert_that (Check.judge (there @ here)) (agreed (at 4. 7. 30.))

let test_a_tiny_spread_does_not_vouch _ =
  let hit = { sure with sd = spread 1e-6 1e-6 } in
  assert_that
    (Check.judge [ read ~hit 4. 7. 30.; read ~hit 6. 7. 30. ])
    (unread Maps_disagree);
  assert_that
    (Check.judge [ read ~hit 6. 7. 30.; read ~hit 6. 7. 30. ])
    (agreed (at 6. 7. 30.))

let test_headings_across_the_half_turn _ =
  assert_that
    (Check.judge [ read 0. 0. 179.; read 0. 0. (-177.) ])
    (agreed (at 0. 0. (-179.)))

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

let test_the_tilt_of_faint_maps _ =
  let faint = looks_down ~sure:{ sure with inliers = 15 } in
  assert_that
    (Check.tilt [ faint 31.; faint 33.; faint 60. ])
    (equal_to (Some 33.));
  assert_that (Check.tilt [ faint 31.; faint 33. ]) (equal_to None);
  assert_that
    (Check.tilt [ faint 60.; looks_down 30.; looks_down 32. ])
    (equal_to (Some 31.))

let () =
  run_test_tt_main
    ("place_check"
    >::: [
           "two maps that agree" >:: test_two_maps_that_agree;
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
           "any spread too wide" >:: test_any_spread_too_wide;
           "the tilt is the middle of the clear maps"
           >:: test_the_tilt_is_the_middle_of_the_clear_maps;
           "the tilt of faint maps" >:: test_the_tilt_of_faint_maps;
           "the larger group wins" >:: test_the_larger_group_wins;
           "a tiny spread does not vouch" >:: test_a_tiny_spread_does_not_vouch;
           "headings across the half turn"
           >:: test_headings_across_the_half_turn;
         ])
