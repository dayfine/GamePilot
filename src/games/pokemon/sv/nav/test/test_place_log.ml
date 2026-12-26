(* The log of places beside a walk (Sv_nav.Place_log), on made-up maps along a
   straight run north and hits that put the player where a case wants them. *)
open OUnit2
open Matchers
module Log = Sv_nav.Place_log

type pose = Sv_nav.Goal_walk.pose = { x : float; y : float; heading : float }
[@@deriving test_matcher, show]

let near = float_equal ~epsilon:0.02
let at x y = match_pose ~x:(near x) ~y:(near y) ~heading:(near 0.)

let map y : Log.map =
  {
    name = Printf.sprintf "m%.0f" y;
    stand = { player = { x = 0.; y; heading = 0. }; tilt = 12. };
  }

let maps = List.map map [ 0.; 1.; 2.; 3.; 4.; 5. ]
let names = List.map (fun (m : Log.map) -> m.name)

let flat : Wire.Camera_place.camera =
  { x = 0.; y = 0.; z = 0.; yaw = 0.; tilt = 12. }

(* The hit that puts the player at [y] in this map: its cameras look level
   along the map's axis, all at one tilt. *)
let hit_at y (m : Log.map) : Wire.Camera_place.hit option =
  Some
    {
      camera = { flat with z = y -. m.stand.player.y };
      inliers = 100;
      matched = 50;
      rival = 5;
      roll = 0.;
      sd = { flat with tilt = 0. };
    }

(* A picture taken [ms] after the start shows the player 200 ms earlier. *)
let picture ms ~maps ~y : Wire.Camera_place.t =
  { seq = 7; t_ms = ms; hits = List.map (hit_at y) maps }

let running =
  let run : Sv_rules.Walk_args.stick_move =
    {
      x = 0.;
      y = 1.;
      right_stick = (0., 0.);
      hold_ms = 10_000;
      jump = false;
      dash = false;
    }
  in
  Log.sent
    (Log.start ~t_ms:0. { x = 0.; y = 0.; heading = 0. })
    ~t_ms:0. [ run ]

let says text =
  matching ~msg:("no " ^ text)
    (fun line -> if Strings.Contains.substring line text then Some () else None)
    (equal_to ())

let test_nearest_three _ =
  assert_that
    (names (Log.nearest maps { x = 0.; y = 2.9; heading = 0. }))
    (elements_are [ equal_to "m3"; equal_to "m2"; equal_to "m4" ])

let straight_on = List.init 12 (fun i -> map (float_of_int i))

let test_others_by_turns_after_a_miss _ =
  let after misses =
    Log.after_misses straight_on ~course:0. ~misses
      { x = 0.; y = 5.1; heading = 90. }
    |> names |> String.concat " "
  in
  let is = equal_to ~printer:Fun.id in
  assert_that (after 0) (is "m5 m6 m4");
  assert_that (after 1) (is "m5 m6 m4 m3 m2 m1");
  assert_that (after 2) (is "m5 m6 m4 m8 m7 m9");
  assert_that (after 3) (is (after 1))

(* These maps stand at right 0. *)
let test_covered_from_the_leftmost_map_on _ =
  let covered x = Log.covered maps { x; y = 9.; heading = 0. } in
  let is = equal_to ~printer:string_of_bool in
  assert_that (covered (-0.1)) (is false);
  assert_that (covered 0.) (is true);
  assert_that (covered 3.) (is true);
  assert_that (Log.covered [] { x = 0.; y = 0.; heading = 0. }) (is false)

let read t ms y =
  let near = Log.nearest maps (Log.due t ~t_ms:ms) in
  Log.read t ~maps:near (picture ms ~maps:near ~y)

(* At 2300 ms the picture is of 2100 ms, the sticks' count 2.0. *)
let test_a_believed_place_moves_the_count _ =
  let after, line = read running 2300. 2.3 in
  assert_that line (says "believed right 0.00 ahead 2.30");
  assert_that line (says "0.30 from the sticks' count");
  assert_that line (says "m2 100 points, rival 5 of 50");
  assert_that (Log.due after ~t_ms:3100.) (at 0. 3.3)

let test_an_unexpected_place_waits_for_a_second _ =
  let once, first = read running 2300. 3.2 in
  let twice, second = read once 2500. 3.4 in
  assert_that first (says "unexpected right 0.00 ahead 3.20");
  assert_that second (says "believed right 0.00 ahead 3.40");
  assert_that (Log.due twice ~t_ms:3300.) (at 0. 4.4)

let test_lost_needs_two _ =
  let once, first = read (Log.lost running) 2300. 2.0 in
  let _, second = read once 2500. 2.2 in
  assert_that first (says "unconfirmed");
  assert_that second (says "believed")

let test_an_unread_picture_changes_nothing _ =
  let near = Log.nearest maps (Log.due running ~t_ms:2300.) in
  let none = List.map (fun _ -> None) near in
  let after, line =
    Log.read running ~maps:near { seq = 7; t_ms = 2300.; hits = none }
  in
  assert_that line (says "unread, fewer than two clear maps [m2 none;");
  assert_that (Log.due after ~t_ms:3100.) (at 0. 3.0)

let () =
  run_test_tt_main
    ("place_log"
    >::: [
           "the three nearest maps" >:: test_nearest_three;
           "others by turns after a miss" >:: test_others_by_turns_after_a_miss;
           "covered from the leftmost map on"
           >:: test_covered_from_the_leftmost_map_on;
           "a believed place moves the count"
           >:: test_a_believed_place_moves_the_count;
           "an unexpected place waits for a second"
           >:: test_an_unexpected_place_waits_for_a_second;
           "lost, a place needs two pictures" >:: test_lost_needs_two;
           "an unread picture changes nothing"
           >:: test_an_unread_picture_changes_nothing;
         ])
