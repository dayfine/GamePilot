(* Sv_avoid.Wall_turn: the ground's motion and the turn from a wall, kept from
   picture to picture. The readings are made up. *)
open OUnit2
open Matchers
module Stall = Sv_avoid.Visual_stall
module Turn = Sv_avoid.Turn_from_wall
module Wall = Sv_avoid.Wall_turn

let both speed_per_s : Stall.bands =
  let band = Some { Stall.speed_per_s; response = 0.99 } in
  { left = band; right = band }

let still = both 0.0003
let running = both 0.2

let look ?(restarted = 0.) ?(steering = Turn.Own) ?(bands = still)
    ?(camera_turns = false) wall t_ms =
  Wall.look wall Sv_rules.Route_legs.nothing_beside ~restarted ~t_ms
    ~camera_turns steering bands

let looks ?restarted ?steering ?bands wall times =
  List.fold_left (look ?restarted ?steering ?bands) wall times

(* Pictures 200 ms apart. *)
let every ~from_ms ~to_ms =
  List.init
    (((to_ms - from_ms) / 200) + 1)
    (fun i -> float_of_int (from_ms + (i * 200)))

let until ms = every ~from_ms:0 ~to_ms:ms
let turn deg = is_some_and (float_equal deg)
let is = equal_to ~printer:string_of_bool

let turns_after_a_second _ =
  let before = looks Wall.start (until 800) in
  let after = looks Wall.start (until 1000) in
  assert_that (Wall.deg before ~restarted:0.) is_none;
  assert_that (Wall.turning before) (is false);
  assert_that (Wall.deg after ~restarted:0.) (turn 120.);
  assert_that (Wall.turning after) (is true)

(* A battle or a scene between two pictures: a stall counts from anew, and a
   turn under way is over. *)
let half_a_second_without_a_picture _ =
  let after_a_gap ms =
    looks Wall.start (until 800 @ [ 800. +. ms ]) |> Wall.deg ~restarted:0.
  in
  assert_that (after_a_gap 490.) (turn 120.);
  assert_that (after_a_gap 510.) is_none;
  let turning = looks Wall.start (until 1000) in
  assert_that (Wall.turning (look turning 1490.)) (is true);
  assert_that (Wall.turning (look turning 1510.)) (is false)

(* The picture moves with the camera, over a player who stands all along. *)
let turns_once_the_camera_is_still _ =
  let nearly_still = both 0.01 in
  let wall = looks ~bands:nearly_still Wall.start (until 800) in
  let seen camera_turns = look ~bands:running ~camera_turns wall 1000. in
  let then_still wall =
    Wall.deg (look ~bands:nearly_still wall 1200.) ~restarted:0.
  in
  assert_that (Wall.turning (seen true)) (is false);
  assert_that (then_still (seen true)) (turn 120.);
  assert_that (then_still (seen false)) is_none

(* A turn made after new stretches had turned the unturned stick 10 to the right
   in all; at 30 the stick itself has gone 20 farther, and the way run stays. *)
let a_new_stretch_keeps_the_way_run _ =
  let wall = looks ~restarted:10. Wall.start (until 1000) in
  assert_that (Wall.deg wall ~restarted:10.) (turn 120.);
  assert_that (Wall.deg wall ~restarted:30.) (turn 100.);
  (* Turned 70 left since, the stick now points left of it by the short way. *)
  assert_that (Wall.deg wall ~restarted:(-60.)) (turn (-170.))

let stands_since_the_gap _ =
  let wall = looks Wall.start (until 800) in
  let wall = looks wall (every ~from_ms:1400 ~to_ms:2400) in
  assert_that (Wall.stands_since wall) (is_some_and (float_equal 1400.))

let since_when_it_stands _ =
  let since = Wall.stands_since in
  let wall = looks Wall.start (every ~from_ms:200 ~to_ms:1000) in
  assert_that (since wall) is_none;
  let wall = look wall 1200. in
  assert_that (since wall) (is_some_and (float_equal 200.));
  let wall = look wall 1400. in
  assert_that (since wall) (is_some_and (float_equal 200.));
  assert_that (since (look ~bands:running wall 1600.)) is_none;
  let unread = look ~bands:Stall.unread wall 1600. in
  assert_that (since unread) is_none;
  assert_that (Wall.turning unread) (is true);
  assert_that (since (look unread 1800.)) (is_some_and (float_equal 200.))

(* The ground stood still in a scene: it tells nothing until the walk's own
   sticks have found the wall too. *)
let stood_while_something_else_steered _ =
  let wall = look Wall.start 0. in
  let wall = looks ~steering:Elsewhere wall (every ~from_ms:200 ~to_ms:1200) in
  assert_that (Wall.stands_since wall) is_none;
  let wall = looks wall (every ~from_ms:1400 ~to_ms:2200) in
  assert_that (Wall.stands_since wall) is_none;
  assert_that
    (Wall.stands_since (look wall 2400.))
    (is_some_and (float_equal 0.))

(* Its first frame is the walk's own, the next ones a dodge's: held all through
   it, or running in it and held only after. *)
let stood_while_a_dodge_steered _ =
  let after_a_dodge bands =
    let wall = look Wall.start 0. in
    let dodge = every ~from_ms:200 ~to_ms:1200 in
    let wall = looks ~steering:Dodge ~bands wall dodge in
    assert_that (Wall.stands_since wall) is_none;
    look wall 1400.
  in
  assert_that
    (Wall.stands_since (after_a_dodge still))
    (is_some_and (float_equal 0.));
  assert_that (Wall.stands_since (after_a_dodge running)) is_none

let in_words _ =
  let wall = look Wall.start 0. in
  let text deg = Wall.text wall ~deg in
  let is way =
    equal_to ~printer:Fun.id
      ("blocked (ground left 0.0003 pictures/s at 0.99, right 0.0003 \
        pictures/s at 0.99), turning " ^ way ^ " at")
  in
  assert_that (text 120.) (is "from it to the right");
  assert_that (text (-120.)) (is "from it to the left");
  assert_that (text 180.) (is "straight back");
  assert_that (text (-180.)) (is "straight back")

let () =
  run_test_tt_main
    ("Sv_avoid.Wall_turn"
    >::: [
           "turns after a second" >:: turns_after_a_second;
           "half a second without a picture" >:: half_a_second_without_a_picture;
           "turns once the camera is still" >:: turns_once_the_camera_is_still;
           "a new stretch keeps the way run" >:: a_new_stretch_keeps_the_way_run;
           "stands since the gap" >:: stands_since_the_gap;
           "since when it stands" >:: since_when_it_stands;
           "stood while a dodge steered" >:: stood_while_a_dodge_steered;
           "stood while something else steered"
           >:: stood_while_something_else_steered;
           "in words" >:: in_words;
         ])
