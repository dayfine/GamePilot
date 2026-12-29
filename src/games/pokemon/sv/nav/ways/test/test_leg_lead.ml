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

let test_a_landmark_leads_before_a_wall _ =
  let both = { (wall 60.) with sights = [ sight "huts" 20. 30. ] } in
  assert_that
    (after (leg ~toward:(To "huts") ~right:Wall huts) [ (3, both) ])
    (is 25.)

let slope_leg = leg ~left:River ~right:Wall to_bare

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

let test_the_middle_reading_across_the_cut _ =
  assert_that
    (after along_wall [ (1, wall 170.); (1, wall (-178.)); (1, wall (-170.)) ])
    (is (-178.))

let test_on_by_the_last _ =
  assert_that (after along_wall [ (3, wall 40.); (20, nothing) ]) (is 40.)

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
           "the middle reading across the cut"
           >:: test_the_middle_reading_across_the_cut;
           "on by the last" >:: test_on_by_the_last;
         ])
