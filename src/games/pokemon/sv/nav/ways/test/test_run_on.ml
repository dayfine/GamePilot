(* The path that leads a walk on without a place (Sv_ways.Run_on). *)
open OUnit2
open Matchers
module Run_on = Sv_ways.Run_on
module Path = Sv_ways.Planned_path

let here heading : Sv_motion.Goal_walk.pose = { x = 0.; y = 0.; heading }

(* Where its one point lies from the start. *)
let course (path : Path.t) =
  Sv_rules.Goal_route.bearing { x = 0.; y = 0. } (List.hd path.points)

let lasts_ms (path : Path.t) =
  match path.ending with After_ms ms -> ms | Last_point -> 0

(* On at this heading, the camera left as it is, for how long. *)
let runs heading for_ms =
  is_some_and
    (all_of
       [
         field course (float_equal ~epsilon:0.5 heading);
         field lasts_ms (equal_to ~printer:string_of_int for_ms);
         field (fun (path : Path.t) -> path.camera) (equal_to Path.Stays);
       ])

let test_the_nearer_the_camera_the_longer _ =
  let on course = Run_on.path (here 10.) ~course ~free:(fun _ -> true) in
  assert_that (on 10.) (runs 10. 2000);
  assert_that (on 30.) (runs 30. 2000);
  assert_that (on 45.) (runs 35. 2000);
  assert_that (on (-60.)) (runs (-15.) 2000);
  assert_that (Some (Run_on.ahead (here 10.))) (runs 10. 2000)

(* 20 degrees apart, on either side of straight back. *)
let test_round_past_straight_back _ =
  let on = Run_on.path (here 170.) ~course:(-170.) ~free:(fun _ -> true) in
  assert_that on (runs (-170.) 2000)

let test_nothing_far_behind_the_camera _ =
  let on course = Run_on.path (here 0.) ~course ~free:(fun _ -> true) in
  assert_that (on 90.) (runs 70. 800);
  assert_that (on 180.) is_none

let test_aside_or_shorter_where_it_is_not_free _ =
  let on free = Run_on.path (here 0.) ~course:0. ~free in
  assert_that (on (fun path -> course path < -1.)) (runs (-10.) 2000);
  assert_that (on (fun path -> lasts_ms path < 1500)) (runs 0. 1000);
  assert_that (on (fun path -> lasts_ms path < 2000)) (runs 0. 1500);
  assert_that (on (fun path -> Float.abs (course path) > 1.)) (runs 10. 2000);
  let short_or_aside path = lasts_ms path < 1500 || course path > 1. in
  assert_that (on short_or_aside) (runs 10. 2000);
  assert_that (on (fun _ -> false)) is_none

let free_of ?(heading = 0.) hazard since_ms =
  Run_on.free
    (Sv_ways.Ground_room.known [ hazard ])
    ~runs:(Sv_ways.Path_sticks.runs Sv_motion.Motion.on_foot ~before:(0., 1.))
    ~since_ms
    (Run_on.ahead (here heading))

(* On at this heading, beside a rock whose near side lies so far to the left all
   along [ahead], and its other side at [far]; seconds of running. *)
let free ?(heading = 0.) ?(ahead = (1., 2.)) ?(far = 3.) ~left since_ms =
  let turned = heading *. Float.pi /. 180. in
  let corner (right, on) : Sv_rules.Goal_route.point =
    {
      x = (right *. cos turned) +. (on *. sin turned);
      y = (on *. cos turned) -. (right *. sin turned);
    }
  in
  let from, upto = ahead in
  let points =
    List.map corner
      [ (-.far, from); (-.left, from); (-.left, upto); (-.far, upto) ]
  in
  free_of ~heading { id = "rock"; kind = Rock; points } since_ms

(* A place believed long ago may be too far off by now. *)
let test_free_while_the_place_is_known_well _ =
  assert_that (free ~left:0.5 0.) (equal_to true);
  assert_that (free ~left:0.35 0.) (equal_to false);
  assert_that (free ~left:0.5 4_000.) (equal_to false);
  assert_that (free ~left:1. 4_000.) (equal_to true)

(* A thin rock half as far to the left as the player may be off by. *)
let test_free_from_every_place_between _ =
  assert_that (free ~left:0.39 ~far:0.42 4_000.) (equal_to false)

let test_not_over_a_drop_or_into_a_wall _ =
  let across kind ahead =
    let points : Sv_rules.Goal_route.point list =
      [ { x = -3.; y = ahead }; { x = 3.; y = ahead } ]
    in
    free_of { id = "line"; kind; points } 0.
  in
  assert_that (across Drop 1.) (equal_to false);
  assert_that (across Wall 1.) (equal_to false);
  assert_that (across Drop 4.) (equal_to true);
  assert_that (across Wall 4.) (equal_to true)

(* Counted just inside the edge of a rock, the player stands beside it: no more
   room is asked for there than at any other place they may be. Deep inside, nothing says
   where they stand. *)
let test_counted_into_a_rock _ =
  assert_that (free ~ahead:(-3., 5.) ~left:(-0.05) 4_000.) (equal_to true);
  assert_that (free ~ahead:(-3., 5.) ~left:(-3.) 4_000.) (equal_to false)

(* Along a rock from the start, the places inside it say nothing. *)
let test_room_beside_the_way _ =
  let along_it left = free ~heading:22.5 ~ahead:(-3., 5.) ~left 0. in
  assert_that (free ~left:0.2 0.) (equal_to false);
  assert_that (along_it 0.25) (equal_to false);
  assert_that (along_it 0.5) (equal_to true)

let test_no_way_to_run_is_not_free _ =
  let free =
    Run_on.free Sv_ways.Ground_room.open_ground
      ~runs:(fun _ -> None)
      ~since_ms:0.
      (Run_on.ahead (here 0.))
  in
  assert_that free (equal_to false)

let () =
  run_test_tt_main
    ("run on"
    >::: [
           "near the camera" >:: test_the_nearer_the_camera_the_longer;
           "not free" >:: test_aside_or_shorter_where_it_is_not_free;
           "free" >:: test_free_while_the_place_is_known_well;
           "room beside" >:: test_room_beside_the_way;
           "no way to run" >:: test_no_way_to_run_is_not_free;
           "past straight back" >:: test_round_past_straight_back;
           "between" >:: test_free_from_every_place_between;
           "drop or wall" >:: test_not_over_a_drop_or_into_a_wall;
           "counted into a rock" >:: test_counted_into_a_rock;
           "far aside" >:: test_nothing_far_behind_the_camera;
         ])
