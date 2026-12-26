(* The sticks that lead a walk on without a place (Sv_walk.Run_on). *)
open OUnit2
open Matchers
module Run_on = Sv_walk.Run_on
module Args = Sv_rules.Walk_args

(* The left stick's angle from straight ahead, for how long. *)
let runs angle hold_ms =
  is_some_and
    (elements_are
       [
         all_of
           [
             field
               (fun (m : Args.stick_move) ->
                 Float.atan2 m.x m.y *. 180. /. Float.pi)
               (float_equal ~epsilon:0.5 angle);
             field
               (fun (m : Args.stick_move) -> m.hold_ms)
               (equal_to ~printer:string_of_int hold_ms);
             field
               (fun (m : Args.stick_move) -> m.right_stick)
               (equal_to (0., 0.));
           ];
       ])

let test_the_nearer_the_camera_the_longer _ =
  let on course = Run_on.moves ~camera:10. ~course ~free:(fun _ -> true) in
  assert_that (on 10.) (runs 0. 2000);
  assert_that (on 30.) (runs 20. 2000);
  assert_that (on 45.) (runs 25. 2000);
  assert_that (on (-60.)) (runs (-25.) 2000)

let test_nothing_far_behind_the_camera _ =
  let on course = Run_on.moves ~camera:0. ~course ~free:(fun _ -> true) in
  assert_that (on 90.) (runs 70. 800);
  assert_that (on 180.) is_none

let test_aside_or_shorter_where_it_is_not_free _ =
  let on free = Run_on.moves ~camera:0. ~course:0. ~free in
  let left = List.for_all (fun (m : Args.stick_move) -> m.x < 0.)
  and short = List.for_all (fun (m : Args.stick_move) -> m.hold_ms < 1500) in
  assert_that (on left) (runs (-10.) 2000);
  assert_that (on short) (runs 0. 1000);
  assert_that (on (fun _ -> false)) is_none

(* A rock .6 to the left of the way: a place believed long ago is too far off. *)
let test_free_while_the_place_is_known_well _ =
  let left = [ (-3., 1.); (-0.6, 1.); (-0.6, 2.); (-3., 2.) ] in
  let ground =
    Sv_nav.Ground_room.known
      [
        {
          id = "rock";
          kind = Rock;
          points =
            List.map (fun (x, y) : Sv_rules.Goal_route.point -> { x; y }) left;
        };
      ]
  in
  let free since_ms =
    Run_on.free ground ~before:(0., 1.) ~since_ms
      { x = 0.; y = 0.; heading = 0. }
      (Run_on.ahead ())
  in
  assert_that (free 0.) (equal_to true);
  assert_that (free 4_000.) (equal_to false)

let () =
  run_test_tt_main
    ("run on"
    >::: [
           "near the camera" >:: test_the_nearer_the_camera_the_longer;
           "not free" >:: test_aside_or_shorter_where_it_is_not_free;
           "free" >:: test_free_while_the_place_is_known_well;
           "far aside" >:: test_nothing_far_behind_the_camera;
         ])
