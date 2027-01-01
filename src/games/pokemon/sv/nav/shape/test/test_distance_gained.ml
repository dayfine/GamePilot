(* Sv_ground_shape.Distance_gained on the movement of a made-up scene. *)
open OUnit2
open Matchers
open Sv_ground_shape
open Made_up_scene

let camera_at _ : Ground_points.camera = { behind; height }

(* The older of two pictures, for a player who came this far between them. *)
let came ?(turned = 0.) ahead =
  { straight with ahead = -.ahead; heading = -.turned }

(* A run of so many pictures, each a step on from the one before. *)
let run ?(from = Distance_gained.start) ?t_ms pictures older =
  match Seen_points.read (shifts ?t_ms ~older []) with
  | None -> assert_failure "the scene shows how it moved"
  | Some seen ->
      List.init pictures (fun _ -> seen)
      |> List.fold_left (Distance_gained.add ~camera_at) from

let seconds s = int_of_float (s *. 1000. /. dt_ms)
let gained ?(s = 10.) run = Distance_gained.in_ms (s *. 1000.) run
let about far = is_some_and (float_equal ~epsilon:(0.1 *. far) far)

let test_nothing_before_so_long_a_run _ =
  assert_that (gained Distance_gained.start) is_none;
  assert_that (gained (run (seconds 9.) straight)) is_none

let test_a_run_straight_on _ =
  assert_that (gained (run (seconds 12.) straight)) (about (50. *. ran))

(* As fast as the sticks ask, or half as fast along a wall. *)
let test_a_slower_run_gains_less _ =
  let half = ran /. 2. in
  assert_that (gained (run (seconds 12.) (came half))) (about (50. *. half))

let test_round_in_a_circle _ =
  let turned = 2. *. Float.pi /. 25. in
  let across = 25. *. ran /. Float.pi in
  assert_that
    (gained (run (seconds 12.) (came ~turned ran)))
    (is_some_and (lt (module Float_ord) (1.3 *. across)))

(* Pictures again a minute later. *)
let test_a_battle_adds_no_time _ =
  let before = run (seconds 6.) straight and t_ms = 70_000. in
  assert_that (gained (run ~from:before ~t_ms (seconds 3.) straight)) is_none;
  assert_that
    (gained (run ~from:before ~t_ms (seconds 5.) straight))
    (about (50. *. ran))

let test_what_was_gained_long_ago_does_not_count _ =
  let before = run (seconds 12.) straight in
  let slow = came (ran /. 10.) in
  assert_that
    (gained (run ~from:before (seconds 11.) slow))
    (is_some_and (lt (module Float_ord) (10. *. ran)))

(* A wall all over the view, down to where next to no ground is left. *)
let test_no_ground_in_view _ =
  let gained_by keep =
    match Seen_points.read (shifts []) with
    | None -> assert_failure "the scene shows how it moved"
    | Some seen ->
        let blind = { seen with points = keep seen.points } in
        List.init (seconds 12.) (fun _ -> blind)
        |> List.fold_left (Distance_gained.add ~camera_at) Distance_gained.start
        |> gained
  in
  let stands = is_some_and (float_equal 0.) in
  assert_that (gained_by (fun _ -> [])) stands;
  let one_on_the_ground points =
    let low, high = List.partition snd points in
    List.hd low :: high
  in
  assert_that (gained_by one_on_the_ground) stands

(* Climbing a steep slope and sliding back down gains no ground. *)
let test_sliding_back_and_forth _ =
  let read older =
    match Seen_points.read (shifts ~older []) with
    | None -> assert_failure "the scene shows how it moved"
    | Some seen -> seen
  in
  let forward = read (came ran) and back = read (came (-.ran)) in
  let pictures =
    List.init (seconds 12.) (fun i -> if i mod 2 = 0 then forward else back)
  in
  let run =
    List.fold_left
      (Distance_gained.add ~camera_at)
      Distance_gained.start pictures
  in
  assert_that (gained run) (is_some_and (lt (module Float_ord) (3. *. ran)))

let suite =
  "distance_gained"
  >::: [
         "nothing before so long a run" >:: test_nothing_before_so_long_a_run;
         "a run straight on" >:: test_a_run_straight_on;
         "a slower run gains less" >:: test_a_slower_run_gains_less;
         "round in a circle" >:: test_round_in_a_circle;
         "a battle adds no time" >:: test_a_battle_adds_no_time;
         "what was gained long ago does not count"
         >:: test_what_was_gained_long_ago_does_not_count;
         "no ground in view" >:: test_no_ground_in_view;
         "sliding back and forth" >:: test_sliding_back_and_forth;
       ]

let () = run_test_tt_main suite
