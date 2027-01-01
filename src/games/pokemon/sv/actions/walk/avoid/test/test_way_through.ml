(* Sv_avoid.Way_through: which turn to make first past several made-up Pokémon. *)
open OUnit2
open Matchers
open Made_up_tracks
module Ways = Sv_avoid.Dodge_ways
module Way = Sv_avoid.Free_way
module Through = Sv_avoid.Way_through
module Pose = Sv_motion.Walk_pose
module Path = Sv_motion.Recorded_path

let on_line = Pose.on_path (Path.straight ~length:20.)
let beside across = Pose.now_at on_line { x = across; y = 0.; heading = 0. }
let turns = [ -45.; -30.; -15.; 0.; 15.; 30.; 45. ]
let wide : Way.room = { left = 1.5; right = 1.5 }

let best ?(pose = on_line) ?(room = wide) ?(held = 0.) ?(rocks = []) tracks =
  let ways : Ways.t =
    {
      at = Pose.at pose;
      heading = Pose.heading pose;
      pace = (0., 0.);
      tracks;
      rocks;
      known = [];
    }
  in
  Through.best ~late_s:0.3 (Through.make ways { pose; room }) ~held turns

let first want =
  matching ~msg:"no turn"
    (fun turns -> List.nth_opt turns 0)
    (float_equal ~epsilon:0.01 want)

let all want = elements_are (List.map (float_equal ~epsilon:0.01) want)

let none_the_least_turning _ =
  assert_that (best []) (all [ 0.; -15.; 15.; -30.; 30.; -45.; 45. ]);
  assert_that (best ~held:30. []) (all [ 30.; 15.; 45.; 0.; -15.; -30.; -45. ])

(* Two so far apart that the middle is clear: straight on between them. *)
let between_two _ =
  assert_that (best [ standing (1.5, 0.8); standing (1.5, -0.8) ]) (first 0.)

(* Two side by side with no way between. *)
let round_two _ =
  let side s = best [ standing (1.8, s *. 0.1); standing (1.8, s *. 0.7) ] in
  assert_that (side 1.) (first (-30.));
  assert_that (side (-1.)) (first 30.)

(* Round the first on the left at once: the second stands there farther on. *)
let one_after_the_other _ =
  let near = standing (1.2, 0.3) and far = standing (2.5, -0.5) in
  assert_that (best [ near; far ]) (all [ -45.; -30.; -15. ]);
  assert_that (best [ far ]) (first 0.)

(* The nearer way round has no room. *)
let within_the_room _ =
  assert_that (best [ standing (1.8, 0.2) ]) (first (-15.));
  assert_that
    (best ~room:{ wide with left = 0.1 } [ standing (1.8, 0.2) ])
    (all [ 45. ]);
  assert_that
    (best ~room:{ wide with right = 0.1 } [ standing (1.8, -0.2) ])
    (all [ -45. ])

let from_beside_the_line _ =
  let one = [ standing (1.5, 0.) ] in
  assert_that (best ~pose:(beside 0.2) one) (first 30.);
  assert_that (best ~pose:(beside (-0.2)) one) (first (-30.));
  assert_that (best ~pose:(beside 0.8) one) (first 0.)

(* It comes from the right and is on the line when the walk is there. *)
let where_a_walking_one_will_be _ =
  let speed = (0., -0.5) in
  assert_that (best [ standing (1.5, 0.7) ]) (first 0.);
  assert_that (best [ walking ~speed (1.5, 0.7) ]) (all [ -45.; -30. ])

let rocks_count_too _ =
  let one = [ standing (1.8, 0.2) ] in
  assert_that (best ~rocks:[ (0.8, -0.4) ] one) (first 0.)

(* On the walk's own way there is more room for longer, then none. *)
let the_least_room_counts_first _ =
  assert_that
    (best ~room:{ wide with right = 0.1 }
       [ standing (2.3, -0.6); standing (2.9, 0.) ])
    (all [ -45. ])

let farther_along_the_line _ =
  let pose = Pose.now_at on_line { x = 0.; y = 3.; heading = 0. } in
  assert_that (best ~pose [ standing (4.2, 0.4) ]) (first (-30.))

(* Past its room on one side, with a Pokémon ahead of it there. *)
let from_past_its_room _ =
  assert_that
    (best ~pose:(beside 0.6) ~room:{ wide with right = 0.1 }
       [ standing (1.1, 0.5) ])
    (all [ -45. ]);
  assert_that
    (best ~pose:(beside (-0.6)) ~room:{ wide with left = 0.1 }
       [ standing (1.1, -0.5) ])
    (all [ 45. ])

(* The turn it is in takes it no farther than its room. *)
let a_held_turn_ends_with_the_room _ =
  assert_that
    (best ~held:(-45.) ~room:{ wide with left = 0.1 } [ standing (1.1, 0.1) ])
    (all [ 45. ])

(* The turn it is in brings it to the right before the next one counts. *)
let the_held_turn_goes_on_at_first _ =
  let one = [ standing (1.7, 0.1) ] in
  assert_that (best one) (first (-30.));
  assert_that (best ~held:15. one) (first 45.)

(* The line bends to the right: straight on leaves it for the outside. *)
let round_a_bend _ =
  let pose = Pose.on_path (Path.of_points [ (0., 0.); (1., 0.); (1., 5.) ]) in
  assert_that (best ~pose [ standing (0.8, 0.8) ]) (first (-15.))

(* The stick points 30 degrees off the line: a turn is from the stick. *)
let from_a_stick_off_the_line _ =
  let pose = Pose.now_at on_line { x = 0.; y = 0.; heading = 30. } in
  assert_that (best ~pose [ standing (1.8, 0.2) ]) (first 15.)

(* The very edge of the room has the most room. *)
let to_the_edge_of_the_room _ =
  assert_that
    (best ~room:{ left = 0.1; right = 0.55 } [ standing (1.8, -0.1) ])
    (first 15.)

(* It is in the way already while the turn is being made. *)
let a_walking_one_during_the_turn _ =
  assert_that (best [ walking ~speed:(-1., -1.) (0.8, 0.8) ]) (first (-30.))

(* What a turn passes on its way counts, not only where it leads. *)
let what_it_passes_while_turning _ =
  assert_that (best [ standing (0.6, 0.1) ]) (all [ -45. ]);
  assert_that (best [ standing (0.3, 0.2) ]) (first 0.)

(* A held turn stays on its side when both sides are clear rather than flipping
   across to the opposite side on small room differences. *)
let held_turn_stays_on_its_side _ =
  let pair = [ standing (2.0, 0.05); standing (2.4, -0.1) ] in
  let chosen = List.hd (best ~held:45. pair) in
  assert_that chosen (gt (module Float_ord) 0.)

let () =
  run_test_tt_main
    ("Sv_avoid.Way_through"
    >::: [
           "none: the least turning" >:: none_the_least_turning;
           "between two" >:: between_two;
           "round two" >:: round_two;
           "one after the other" >:: one_after_the_other;
           "within the room" >:: within_the_room;
           "from beside the line" >:: from_beside_the_line;
           "where a walking one will be" >:: where_a_walking_one_will_be;
           "rocks count too" >:: rocks_count_too;
           "the least room counts first" >:: the_least_room_counts_first;
           "farther along the line" >:: farther_along_the_line;
           "from past its room" >:: from_past_its_room;
           "a held turn ends with the room" >:: a_held_turn_ends_with_the_room;
           "the held turn goes on at first" >:: the_held_turn_goes_on_at_first;
           "round a bend" >:: round_a_bend;
           "from a stick off the line" >:: from_a_stick_off_the_line;
           "to the edge of the room" >:: to_the_edge_of_the_room;
           "a walking one during the turn" >:: a_walking_one_during_the_turn;
           "what it passes while turning" >:: what_it_passes_while_turning;
           "held turn stays on its side" >:: held_turn_stays_on_its_side;
         ])
