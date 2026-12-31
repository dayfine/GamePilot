(* Where a leg leads (Sv_ways.Leg_lead), rule by rule: made-up pictures, five a
   second, with the camera at 0 degrees where nothing else is said. *)
open OUnit2
open Matchers
open Sv_rules.Route_legs
open Made_up_legs
module Lead = Sv_ways.Leg_lead

(* The heading after these pictures, on a leg begun at this heading. *)
let after ?(step_ms = 200.) ?(came = 0.) leg pictures =
  Lead.heading (watch Lead.look ~step_ms (Lead.start leg ~came) pictures)

let is = float_equal ~epsilon:0.01

let wall ?(camera = 0.) on_right =
  { nothing with camera; walls = { on_left = None; on_right = Some on_right } }

let wall_on_left on_left =
  { nothing with walls = { on_left = Some on_left; on_right = None } }

let bed heading = { nothing with riverbed = Some heading }
let huts = Scene Dialog

let test_where_it_sets_off_to _ =
  assert_that (after ~came:20. (leg huts) []) (is 20.);
  assert_that (after ~came:20. (leg ~go:(To_the Right) huts) []) (is 110.);
  assert_that (after ~came:20. (leg ~go:(To_the Left) huts) []) (is (-70.));
  assert_that (after ~came:170. (leg ~go:(To_the Right) huts) []) (is (-100.));
  assert_that (after ~came:20. (leg huts) [ (9, nothing) ]) (is 20.)

let test_to_a_landmark's_middle _ =
  let to_huts = leg ~toward:(To "huts") huts in
  assert_that (after to_huts [ (3, shows [ sight "huts" 20. 30. ]) ]) (is 25.);
  assert_that (after to_huts [ (3, shows [ sight "tree" 20. 30. ]) ]) (is 0.);
  assert_that (after to_huts [ (3, shows [ sight "huts" 0. 10. ]) ]) (is 5.);
  assert_that
    (after to_huts [ (3, shows [ sight "huts" 175. (-165.) ]) ])
    (is (-175.))

let test_past_a_landmark_on_its_open_side _ =
  let past on = leg ~toward:(Pass { landmark = "tree"; on }) huts in
  let tree = (3, shows [ sight "tree" 20. 30. ]) in
  assert_that (after (past Right) [ tree ]) (is 20.);
  assert_that (after (past Left) [ tree ]) (is 30.)

let along_wall = leg ~right:Wall huts

let test_along_a_wall _ =
  assert_that (after along_wall [ (3, wall 40.) ]) (is 40.);
  assert_that
    (after (leg ~left:Wall huts) [ (3, wall_on_left (-40.)) ])
    (is (-40.));
  assert_that (after along_wall [ (3, wall_on_left (-40.)) ]) (is 0.);
  assert_that (after (leg huts) [ (3, wall 40.) ]) (is 0.)

let test_between_two_walls _ =
  let both =
    { nothing with walls = { on_left = Some (-40.); on_right = Some 80. } }
  in
  let between_walls = leg ~left:Wall ~right:Wall huts in
  assert_that (after between_walls [ (3, both) ]) (is 20.);
  assert_that (after between_walls [ (3, wall_on_left (-40.)) ]) (is (-40.));
  assert_that (after between_walls [ (3, wall 40.) ]) (is 40.)

let test_a_wall_near_the_way_changes_nothing _ =
  assert_that (after along_wall [ (3, wall ~camera:30. 39.) ]) (is 30.);
  assert_that (after along_wall [ (3, wall ~camera:30. 41.) ]) (is 41.);
  assert_that (after (leg ~left:Wall huts) [ (3, wall_on_left (-9.)) ]) (is 0.);
  assert_that (after along_wall [ (3, wall ~camera:(-175.) 178.) ]) (is (-175.))

let to_bare = On_ground { ground = Bare; after = Some Grass }
let slope_leg = leg ~left:River ~right:Wall to_bare

let test_down_to_the_river _ =
  assert_that (after (leg ~left:River to_bare) [ (3, bed (-40.)) ]) (is (-40.));
  assert_that (after (leg ~right:River to_bare) [ (3, bed 40.) ]) (is 40.);
  let whatever_came_first = On_ground { ground = Bare; after = None } in
  assert_that
    (after (leg ~right:River whatever_came_first) [ (3, bed 40.) ])
    (is 40.);
  assert_that (after (leg to_bare) [ (3, bed 40.) ]) (is 0.);
  assert_that (after (leg ~right:River huts) [ (3, bed 40.) ]) (is 0.);
  let to_grass = On_ground { ground = Grass; after = Some Bare } in
  assert_that (after (leg ~right:River to_grass) [ (3, bed 40.) ]) (is 0.);
  assert_that (after (leg ~right:River to_bare) [ (3, bed 9.) ]) (is 0.)

let test_between_the_wall_and_the_river _ =
  let both wall_deg bed_deg =
    { (wall wall_deg) with riverbed = Some bed_deg }
  in
  let slope = leg ~left:River ~right:Wall to_bare in
  assert_that (after slope [ (3, both 90. 40.) ]) (is 65.);
  assert_that (after slope [ (3, both 5. (-60.)) ]) (is (-27.5));
  assert_that (after slope [ (3, both 40. (-30.)) ]) (is 0.);
  assert_that (after slope [ (3, both (-170.) 150.) ]) (is 170.);
  assert_that (after slope [ (3, wall 90.) ]) (is 90.);
  assert_that (after slope [ (3, bed 40.) ]) (is 40.)

let seen_from camera look = { look with Shown.camera }
let river_then_none = [ (3, bed 20.); (6, nothing) ]

let test_a_wall_alone_leads_nobody_to_it_after_the_river _ =
  let after_the_river leg wall = after leg (river_then_none @ [ (3, wall) ]) in
  assert_that (after_the_river slope_leg (wall 90.)) (is 20.);
  assert_that (after_the_river slope_leg (wall (-40.))) (is (-40.));
  assert_that (after slope_leg [ (3, wall 90.) ]) (is 90.);
  let mirrored = leg ~left:Wall ~right:River to_bare in
  assert_that (after_the_river mirrored (wall_on_left (-40.))) (is 20.);
  assert_that (after_the_river mirrored (wall_on_left 60.)) (is 60.)

let test_a_wall_near_where_the_river_led_leads _ =
  let after_the_river leg wall = after leg (river_then_none @ [ (3, wall) ]) in
  assert_that (after_the_river slope_leg (wall 29.)) (is 29.);
  assert_that (after_the_river slope_leg (wall 31.)) (is 20.);
  let mirrored = leg ~left:Wall ~right:River to_bare in
  assert_that (after_the_river mirrored (wall_on_left 11.)) (is 11.);
  assert_that (after_the_river mirrored (wall_on_left 9.)) (is 20.)

let test_small_turns_to_a_wall_do_not_add_up _ =
  let further = List.map (fun at -> (6, wall at)) [ 29.; 38.; 47.; 56. ] in
  assert_that (after slope_leg (river_then_none @ further)) (is 29.)

(* The camera swings to the wall in steps too small to leave the heading. *)
let test_a_camera_swinging_to_a_far_wall_leads_nobody _ =
  let swing = List.init 8 (fun i -> 28. +. (8. *. float_of_int i)) in
  let on_the_way = List.map (fun camera -> (1, wall ~camera 90.)) swing in
  assert_that
    (after slope_leg
       (river_then_none @ [ (3, wall ~camera:20. 90.) ] @ on_the_way))
    (is 20.)

let test_a_wall_just_short_of_a_slow_camera_leads _ =
  let swing = List.init 31 (fun i -> 34. +. (2. *. float_of_int i)) in
  let short_of camera = (1, wall ~camera (camera -. 5.)) in
  assert_that
    (after slope_leg
       (river_then_none
       @ [ (3, wall ~camera:34. 29.) ]
       @ List.map short_of swing))
    (is 94.)

(* Not seen for 10 s, the huts are looked for to the right, then to the left. *)
let test_nor_does_it_end_a_search _ =
  let to_huts = leg ~left:River ~right:Wall ~toward:(To "huts") to_bare in
  let begun = [ (3, bed 0.); (60, nothing) ] in
  assert_that (after to_huts begun) (is 50.);
  assert_that
    (after to_huts (begun @ [ (20, wall ~camera:50. 90.) ]))
    (is (-50.))

(* As after a dodge: the camera is turned away from where the walk leads. *)
let test_a_river_cut_off_by_the_picture_does_not_lead _ =
  let slope = leg ~left:River to_bare in
  let after_a_dodge river =
    after slope (river_then_none @ [ (3, seen_from 70. (bed river)) ])
  in
  assert_that (after_a_dodge 44.) (is 20.);
  assert_that (after_a_dodge 46.) (is 46.);
  assert_that (after slope [ (3, bed 40.) ]) (is 40.)

let test_a_landmark_leads_before_a_wall _ =
  let both = { (wall 60.) with sights = [ sight "huts" 20. 30. ] } in
  assert_that
    (after (leg ~toward:(To "huts") ~right:Wall huts) [ (3, both) ])
    (is 25.)

let test_three_readings_in_a_second _ =
  assert_that (after along_wall [ (2, wall 40.) ]) (is 0.);
  assert_that (after along_wall [ (3, wall 40.) ]) (is 40.);
  assert_that (after ~step_ms:501. along_wall [ (9, wall 40.) ]) (is 0.);
  assert_that (after ~step_ms:500. along_wall [ (3, wall 40.) ]) (is 40.);
  assert_that (after slope_leg [ (2, wall 40.); (2, bed 40.) ]) (is 0.)

let test_one_wrong_reading_turns_nothing _ =
  let with_wrong wrong =
    let right n = (n, wall 40.) and wrong = (1, wall wrong) in
    assert_that (after along_wall [ right 2; wrong ]) (is 40.);
    assert_that (after along_wall [ right 1; wrong; right 1 ]) (is 40.);
    assert_that (after along_wall [ wrong; right 2 ]) (is 40.);
    assert_that (after along_wall [ right 3; wrong ]) (is 40.)
  in
  with_wrong 90.;
  with_wrong (-20.)

(* {1 A leg that sets off to a side} *)

let test_what_is_beside_waits_for_the_turn _ =
  let to_the_right = leg ~go:(To_the Right) ~right:Wall huts in
  let to_the_left = leg ~go:(To_the Left) ~right:Wall huts in
  assert_that (after to_the_right [ (3, wall 8.) ]) (is 90.);
  assert_that (after to_the_right [ (3, wall ~camera:44. 60.) ]) (is 90.);
  assert_that (after to_the_right [ (3, wall ~camera:45. 60.) ]) (is 60.);
  assert_that
    (after to_the_left [ (3, wall ~camera:(-44.) (-60.)) ])
    (is (-90.));
  assert_that
    (after to_the_left [ (3, wall ~camera:(-45.) (-60.)) ])
    (is (-60.));
  assert_that
    (after ~came:170. to_the_right [ (3, wall ~camera:(-150.) (-120.)) ])
    (is (-100.));
  assert_that
    (after ~came:170. to_the_right [ (3, wall ~camera:(-145.) (-120.)) ])
    (is (-120.))

(* As after a dodge or a battle at the leg's start. *)
let test_a_turn_the_wrong_way_is_not_the_leg's _ =
  let to_the_right = leg ~go:(To_the Right) ~right:Wall huts in
  let to_the_left = leg ~go:(To_the Left) ~right:Wall huts in
  assert_that (after to_the_right [ (3, wall ~camera:(-50.) (-20.)) ]) (is 90.);
  assert_that (after to_the_left [ (3, wall ~camera:50. 80.) ]) (is (-90.))

let test_once_turned_it_may_look_back _ =
  let to_the_right = leg ~go:(To_the Right) ~right:Wall huts in
  assert_that
    (after to_the_right
       [ (1, { nothing with camera = 45. }); (3, wall ~camera:20. 40.) ])
    (is 40.)

let test_a_landmark_leads_before_the_turn_is_done _ =
  assert_that
    (after
       (leg ~go:(To_the Right) ~toward:(To "huts") huts)
       [ (3, shows [ sight "huts" 20. 30. ]) ])
    (is 25.)

let turned camera = { nothing with camera }

(* Pictures 0.2 s apart: the first with the camera turned begins the search. *)
let test_half_round_first_for_a_landmark _ =
  let to_the side = leg ~go:(To_the side) ~toward:(To "huts") huts in
  assert_that (after ~came:20. (to_the Right) []) (is 70.);
  assert_that (after ~came:20. (to_the Left) []) (is (-30.));
  assert_that (after ~came:(-170.) (to_the Left) []) (is 140.);
  let past = Pass { landmark = "tree"; on = Right } in
  assert_that (after (leg ~go:(To_the Left) ~toward:past huts) []) (is (-50.));
  assert_that (after (to_the Left) [ (15, turned (-45.)) ]) (is (-50.));
  assert_that (after (to_the Left) [ (16, turned (-45.)) ]) (is (-90.));
  assert_that (after (to_the Right) [ (16, turned 45.) ]) (is 90.)

let to_huts_on_the_left = leg ~go:(To_the Left) ~toward:(To "huts") huts

let test_the_way_round_is_no_time_to_look _ =
  assert_that
    (after to_huts_on_the_left [ (20, nothing); (14, turned (-50.)) ])
    (is (-50.));
  assert_that
    (after to_huts_on_the_left [ (20, nothing); (15, turned (-50.)) ])
    (is (-90.))

(* As after a battle. *)
let test_a_gap_is_no_time_to_look _ =
  assert_that
    (after ~step_ms:1_001. to_huts_on_the_left [ (9, turned (-50.)) ])
    (is (-50.));
  assert_that
    (after ~step_ms:1_000. to_huts_on_the_left [ (4, turned (-50.)) ])
    (is (-90.))

(* As in a dodge. *)
let test_turned_away_is_no_time_to_look _ =
  let away = (20, turned 0.) in
  assert_that
    (after to_huts_on_the_left [ (6, turned (-50.)); away; (9, turned (-50.)) ])
    (is (-50.));
  assert_that
    (after to_huts_on_the_left
       [ (6, turned (-50.)); away; (10, turned (-50.)) ])
    (is (-90.))

(* Two seconds of looking, half a minute without a picture, and one more. *)
let test_looking_goes_on_after_a_gap _ =
  let after_all times =
    List.map (fun at_ms -> { (turned (-50.)) with at_ms }) times
    |> List.fold_left Lead.look (Lead.start to_huts_on_the_left ~came:0.)
    |> Lead.heading
  in
  let looked = [ 0.; 500.; 1_000.; 1_500.; 2_000.; 32_000.; 32_500. ] in
  assert_that (after_all looked) (is (-50.));
  assert_that (after_all (looked @ [ 33_000. ])) (is (-90.))

let test_what_led_once_ends_the_search _ =
  let seen = { (turned (-50.)) with sights = [ sight "huts" (-40.) (-30.) ] } in
  assert_that
    (after to_huts_on_the_left [ (3, seen); (30, turned (-50.)) ])
    (is (-35.));
  let wall = { (turned (-50.)) with walls = (wall (-20.)).walls } in
  assert_that
    (after
       (leg ~go:(To_the Left) ~toward:(To "huts") ~right:Wall huts)
       [ (4, wall); (30, turned (-50.)) ])
    (is (-20.))

(* Its landmark led to 30 degrees on the left before it began. *)
let test_seen_before_it_began _ =
  let after pictures =
    Lead.start ~seen:(-30.) to_huts_on_the_left ~came:0. |> fun start ->
    Lead.heading (watch Lead.look ~step_ms:200. start pictures)
  in
  assert_that (after []) (is (-30.));
  assert_that (after [ (20, turned (-30.)) ]) (is (-30.));
  assert_that (after [ (3, shows [ sight "huts" 20. 30. ]) ]) (is 25.)

(* A wall read before the camera is round is one beside the way before. *)
let test_seen_before_it_began_with_a_wall_beside _ =
  let after ~seen pictures =
    let leg = { to_huts_on_the_left with beside = along_wall.beside } in
    let start = Lead.start ~seen leg ~came:0. in
    Lead.heading (watch Lead.look ~step_ms:200. start pictures)
  in
  let turning = (5, wall 8.) in
  assert_that (after ~seen:(-60.) [ turning ]) (is (-60.));
  assert_that (after ~seen:(-30.) [ turning ]) (is (-30.));
  let round = (3, wall ~camera:(-30.) 5.) in
  assert_that (after ~seen:(-30.) [ turning; round ]) (is 5.)

(* The player was told to run to 48 degrees, and the camera is still on its way
   there: the landmark lies a little to the left of the one, far to the right of
   the other. *)
let test_seen_before_it_began_with_the_camera_behind _ =
  let past = leg ~toward:(Pass { landmark = "tree"; on = Right }) in
  let beside_a_wall = past ~left:Wall (Passed "tree") in
  let after seen pictures =
    let start = Lead.start ~seen beside_a_wall ~came:48. in
    Lead.heading (watch Lead.look ~step_ms:200. start pictures)
  in
  let wall camera = { (wall_on_left (-22.)) with camera } in
  assert_that (after 47. [ (5, wall 15.) ]) (is 47.);
  assert_that (after 49. [ (5, wall 15.) ]) (is 49.);
  assert_that (after 47. [ (5, wall 36.) ]) (is 47.);
  assert_that (after 47. [ (5, wall 15.); (3, wall 38.) ]) (is (-22.))

(* First seen to the left, then read to the right: the turn ends there, and the
   wall counts from then on. *)
let test_seen_before_it_began_and_read_elsewhere _ =
  let leg = { to_huts_on_the_left with beside = along_wall.beside } in
  let after pictures =
    let start = Lead.start ~seen:(-60.) leg ~came:0. in
    Lead.heading (watch Lead.look ~step_ms:200. start pictures)
  in
  let huts = (3, shows [ sight "huts" 25. 35. ]) in
  assert_that (after [ huts; (8, wall ~camera:0. 60.) ]) (is 30.);
  assert_that (after [ huts; (8, wall ~camera:30. 60.) ]) (is 60.)

let test_the_middle_reading_across_the_cut _ =
  assert_that
    (after along_wall [ (1, wall 170.); (1, wall (-178.)); (1, wall (-170.)) ])
    (is (-178.))

let test_on_by_the_last _ =
  assert_that (after along_wall [ (3, wall 40.); (20, nothing) ]) (is 40.)

let to_huts = leg ~toward:(To "huts") huts

(* Five pictures a second. *)
let seconds n picture = (5 * n, picture)
let huts_at left right = (3, shows [ sight "huts" left right ])

(* 10 degrees to one side of where the camera looked. *)
let on_the_right = huts_at 5. 15.
let on_the_left = huts_at (-15.) (-5.)
let facing camera = { nothing with camera }

let test_a_lost_landmark_is_looked_for _ =
  let unseen n = [ on_the_right; seconds n nothing ] in
  assert_that (after to_huts (unseen 9)) (is 10.);
  assert_that (after to_huts (unseen 11)) (is 60.);
  assert_that (after to_huts [ on_the_left; seconds 11 nothing ]) (is (-60.));
  let from_the_right = { (facing 40.) with sights = [ sight "huts" 5. 15. ] } in
  assert_that
    (after to_huts [ (3, from_the_right); seconds 11 (facing 40.) ])
    (is (-40.))

(* Once the camera looks there, as long on one side as on the other. *)
let test_then_to_the_other_side _ =
  let lost = [ on_the_right; seconds 11 nothing ] in
  let there n = lost @ [ seconds n (facing 60.) ] in
  assert_that (after to_huts (lost @ [ seconds 30 nothing ])) (is 60.);
  assert_that (after to_huts (there 2)) (is 60.);
  assert_that (after to_huts (there 4)) (is (-40.));
  let both n = there 4 @ [ seconds n (facing (-40.)) ] in
  assert_that (after to_huts (both 2)) (is (-40.));
  assert_that (after to_huts (both 4)) (is 10.);
  assert_that (after to_huts (both 11)) (is 10.);
  assert_that (after to_huts (both 14)) (is 60.)

let test_found_again_it_leads _ =
  assert_that
    (after to_huts [ on_the_right; seconds 11 nothing; huts_at 50. 60. ])
    (is 55.);
  let there = facing 60. in
  assert_that
    (after to_huts
       [ on_the_right; seconds 11 nothing; huts_at 50. 60.; seconds 8 there ])
    (is 55.);
  assert_that
    (after to_huts
       [ on_the_right; seconds 8 nothing; huts_at 25. 35.; seconds 8 nothing ])
    (is 30.)

let test_read_now_and_then_it_is_not_lost _ =
  let after_one sight =
    after to_huts
      [ on_the_right; seconds 8 nothing; (1, sight); seconds 8 nothing ]
  in
  assert_that (after_one (shows [ sight "huts" 10. 20. ])) (is 10.);
  assert_that (after_one (shows [ sight "huts" 20. 30. ])) (is 60.)

(* Two readings lead nowhere, and the search goes on as it would have. *)
let test_a_brief_sight_changes_no_search _ =
  let seen = { (facing 60.) with sights = [ sight "huts" 50. 60. ] } in
  let lost = [ on_the_right; seconds 11 nothing; (2, seen) ] in
  assert_that (after to_huts (lost @ [ seconds 4 (facing 60.) ])) (is (-40.));
  let where_it_was = { seen with sights = [ sight "huts" 5. 15. ] } in
  assert_that
    (after to_huts
       [
         on_the_right;
         seconds 11 nothing;
         (1, where_it_was);
         seconds 4 (facing 60.);
       ])
    (is (-40.));
  assert_that
    (after to_huts
       (lost @ [ seconds 4 (facing 60.); seconds 4 (facing (-40.)) ]))
    (is 10.);
  let seen_left =
    { (facing (-40.)) with sights = [ sight "huts" (-50.) (-40.) ] }
  in
  assert_that
    (after to_huts
       [
         on_the_right;
         seconds 11 nothing;
         seconds 4 (facing 60.);
         seconds 1 (facing (-40.));
         (1, seen_left);
         seconds 1 (facing (-40.));
       ])
    (is (-40.));
  let wrong = (1, shows [ sight "huts" (-35.) (-25.) ]) in
  assert_that
    (after to_huts [ on_the_right; wrong; seconds 11 nothing ])
    (is 60.)

(* A tree to be passed on its left leads by its left end. *)
let test_one_gone_by_is_not_looked_for _ =
  let past on = leg ~toward:(Pass { landmark = "tree"; on }) huts in
  let tree left right = (3, shows [ sight "tree" left right ]) in
  let gone tree = [ tree; seconds 40 nothing ] in
  assert_that (after (past Right) (gone (tree 20. 30.))) (is 20.);
  assert_that (after (past Right) (gone (tree (-5.) 10.))) (is (-5.));
  assert_that (after (past Left) (gone (tree (-30.) (-20.)))) (is (-20.));
  assert_that (after (past Right) (gone (tree (-20.) (-10.)))) (is (-70.));
  assert_that (after (past Left) (gone (tree 15. 25.))) (is 75.)

(* A wall that leads is way enough. *)
let test_not_looked_for_along_a_wall _ =
  let along = leg ~toward:(To "huts") ~right:Wall huts in
  assert_that (after along [ on_the_right; seconds 30 (wall 40.) ]) (is 40.)

(* The huts lead at 10 degrees, then 1.1 s pass before every picture. *)
let test_a_battle_is_no_time_unseen _ =
  let pictures =
    List.init 3 (fun i -> { (snd on_the_right) with at_ms = 200. *. float i })
    @ List.init 20 (fun i ->
          { nothing with at_ms = 400. +. (1_100. *. float (i + 1)) })
  in
  let t = List.fold_left Lead.look (Lead.start to_huts ~came:0.) pictures in
  assert_that (Lead.heading t) (is 10.)

(* Where it runs, and whether it looked in vain. *)
let looked leg pictures =
  let t = watch Lead.look ~step_ms:200. (Lead.start leg ~came:0.) pictures in
  (Lead.heading t, Lead.in_vain t)

let not_yet heading = pair (is heading) (equal_to ~printer:string_of_bool false)
let in_vain heading = pair (is heading) (equal_to ~printer:string_of_bool true)

let test_never_seen _ =
  let unseen = [ seconds 11 nothing ] in
  let right = unseen @ [ seconds 4 (facing 50.) ] in
  let both = right @ [ seconds 4 (facing (-50.)) ] in
  assert_that (looked to_huts [ seconds 9 nothing ]) (not_yet 0.);
  assert_that (looked to_huts unseen) (not_yet 50.);
  assert_that (looked to_huts right) (not_yet (-50.));
  assert_that (looked to_huts both) (in_vain 0.);
  assert_that
    (looked to_huts_on_the_left
       [ seconds 4 (facing (-50.)); seconds 11 (facing (-90.)) ])
    (not_yet (-140.))

let test_not_in_vain_once_it_leads _ =
  let both =
    [ seconds 11 nothing; seconds 4 (facing 50.); seconds 4 (facing (-50.)) ]
  in
  assert_that (looked to_huts (both @ [ on_the_right ])) (not_yet 10.)

let test_not_in_vain_along_a_wall _ =
  let along = leg ~toward:(To "huts") ~right:Wall huts in
  assert_that
    (looked along [ seconds 30 { (wall 40.) with camera = 40. } ])
    (not_yet 40.)

let test_in_vain_only_if_never_seen _ =
  let searched =
    [ seconds 11 nothing; seconds 4 (facing 60.); seconds 4 (facing (-40.)) ]
  in
  assert_that (looked to_huts (on_the_right :: searched)) (not_yet 10.);
  assert_that (looked (leg huts) [ seconds 60 nothing ]) (not_yet 0.)

let () =
  run_test_tt_main
    ("leg lead"
    >::: [
           "where it sets off to" >:: test_where_it_sets_off_to;
           "to a landmark's middle" >:: test_to_a_landmark's_middle;
           "past a landmark on its open side"
           >:: test_past_a_landmark_on_its_open_side;
           "along a wall" >:: test_along_a_wall;
           "a wall near the way changes nothing"
           >:: test_a_wall_near_the_way_changes_nothing;
           "down to the river" >:: test_down_to_the_river;
           "between the wall and the river"
           >:: test_between_the_wall_and_the_river;
           "a wall far past the river leads nobody to it"
           >:: test_a_wall_alone_leads_nobody_to_it_after_the_river;
           "a wall near where the river led leads"
           >:: test_a_wall_near_where_the_river_led_leads;
           "small turns to a wall do not add up"
           >:: test_small_turns_to_a_wall_do_not_add_up;
           "a camera swinging to a far wall leads nobody"
           >:: test_a_camera_swinging_to_a_far_wall_leads_nobody;
           "but one just short of a slow camera leads"
           >:: test_a_wall_just_short_of_a_slow_camera_leads;
           "nor does it end a search" >:: test_nor_does_it_end_a_search;
           "a river cut off by the picture does not lead"
           >:: test_a_river_cut_off_by_the_picture_does_not_lead;
           "a landmark leads before a wall"
           >:: test_a_landmark_leads_before_a_wall;
           "between two walls" >:: test_between_two_walls;
           "three readings in a second" >:: test_three_readings_in_a_second;
           "one wrong reading turns nothing"
           >:: test_one_wrong_reading_turns_nothing;
           "what is beside waits for the turn"
           >:: test_what_is_beside_waits_for_the_turn;
           "a turn the wrong way is not the leg's"
           >:: test_a_turn_the_wrong_way_is_not_the_leg's;
           "once turned it may look back" >:: test_once_turned_it_may_look_back;
           "a landmark leads before the turn is done"
           >:: test_a_landmark_leads_before_the_turn_is_done;
           "half round first for a landmark"
           >:: test_half_round_first_for_a_landmark;
           "the way round is no time to look"
           >:: test_the_way_round_is_no_time_to_look;
           "a gap is no time to look" >:: test_a_gap_is_no_time_to_look;
           "turned away is no time to look"
           >:: test_turned_away_is_no_time_to_look;
           "looking goes on after a gap" >:: test_looking_goes_on_after_a_gap;
           "what led once ends the search"
           >:: test_what_led_once_ends_the_search;
           "seen before it began" >:: test_seen_before_it_began;
           "seen before it began, with a wall beside"
           >:: test_seen_before_it_began_with_a_wall_beside;
           "seen before it began, with the camera behind"
           >:: test_seen_before_it_began_with_the_camera_behind;
           "seen before it began and read elsewhere"
           >:: test_seen_before_it_began_and_read_elsewhere;
           "the middle reading across the cut"
           >:: test_the_middle_reading_across_the_cut;
           "on by the last" >:: test_on_by_the_last;
           "a lost landmark is looked for where it was"
           >:: test_a_lost_landmark_is_looked_for;
           "then to the other side" >:: test_then_to_the_other_side;
           "found again it leads" >:: test_found_again_it_leads;
           "read now and then it is not lost"
           >:: test_read_now_and_then_it_is_not_lost;
           "a brief sight changes no search"
           >:: test_a_brief_sight_changes_no_search;
           "one gone by is not looked for"
           >:: test_one_gone_by_is_not_looked_for;
           "not looked for along a wall" >:: test_not_looked_for_along_a_wall;
           "a battle is no time unseen" >:: test_a_battle_is_no_time_unseen;
           "never seen, it is looked for on both sides" >:: test_never_seen;
           "not in vain once it leads" >:: test_not_in_vain_once_it_leads;
           "not in vain along a wall" >:: test_not_in_vain_along_a_wall;
           "in vain only if never seen" >:: test_in_vain_only_if_never_seen;
         ])
