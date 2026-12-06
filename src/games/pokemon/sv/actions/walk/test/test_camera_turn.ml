(* Sv_autostory.Camera_turn: closed-loop camera turns toward a compass heading
   via minimap N readings, including retry on transient single-frame unread
   flickers and failing with [direction_unread] when N stays unreadable.

   Fakes: [fake_game_steps] feeds a scripted queue of north-angle readings and
   records right-stick pushes without a live console. *)

open OUnit2
open Matchers
module CT = Sv_autostory.Camera_turn

let north_angle_of_deg heading_deg =
  let d = Float.rem (360. -. heading_deg) 360. in
  let d = if d < 0. then d +. 360. else d in
  d /. 360. *. 2. *. Float.pi

let fake_game_steps ?(by_map = []) readings =
  let queue = ref readings in
  let map_queue = ref by_map in
  let pushes = ref 0 in
  let steps : CT.game_steps =
    {
      read_north =
        (fun () ->
          match !queue with
          | [] -> None
          | r :: rest ->
              queue := rest;
              r);
      submit =
        (fun cs ->
          (* A wait alone pushes nothing. *)
          if List.exists (function Wire.Wait _ -> false | _ -> true) cs then
            incr pushes);
      read_north_by_map =
        (fun () ->
          match !map_queue with
          | [] -> None
          | r :: rest ->
              map_queue := rest;
              r);
      unlock_minimap = (fun () -> Ok ());
      log = (fun _ -> ());
    }
  in
  (steps, pushes)

let test_retries_transient_unread _ =
  let steps, pushes =
    fake_game_steps
      [
        Some (north_angle_of_deg 260.);
        None;
        None;
        Some (north_angle_of_deg 270.);
      ]
  in
  let res = CT.face steps ~heading_deg:270. in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that !pushes (equal_to 1)

(* A wild Pokémon's icon on the N: the nudge does not uncover it, a wait
   does. Each unread attempt reads 5 times. *)
let test_hidden_north_waits_for_an_icon_to_move _ =
  let unread n = List.init n (fun _ -> None) in
  let steps, pushes =
    fake_game_steps (unread 10 @ unread 5 @ [ Some (north_angle_of_deg 270.) ])
  in
  let res = CT.face steps ~heading_deg:270. in
  assert_that res (is_ok_and_holds (equal_to ()));
  (* One nudge (a push), then waits, which push nothing. *)
  assert_that !pushes (equal_to 1)

(* The N stays hidden: the nudge and the waits fail, the map gives 260 deg,
   one push, then 270 deg from the map again. *)
let test_hidden_north_read_from_the_map _ =
  let steps, pushes =
    fake_game_steps
      ~by_map:[ Some (north_angle_of_deg 260.); Some (north_angle_of_deg 270.) ]
      []
  in
  let res = CT.face steps ~heading_deg:270. in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_bool "expected pushes" (!pushes > 1)

let test_fails_when_persistently_unread _ =
  let steps, _ = fake_game_steps [ None; None; None; None; None ] in
  let res = CT.face steps ~heading_deg:270. in
  assert_that res
    (is_error_and_holds
       (matching
          (fun (c : Engine_run.Failure.cause) -> Some c.code)
          (equal_to "direction_unread")))

(* The Academy's objective marker covers the N once the camera faces north:
   after one push from 90 deg the N reads no more. *)
let test_hidden_north_after_push_arrives _ =
  let steps, pushes =
    fake_game_steps [ Some (north_angle_of_deg 90.); None; None; None; None ]
  in
  let res = CT.face steps ~heading_deg:0. in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that !pushes (equal_to 1)

(* The camera starts facing the marker: one nudge, then the N reads at 10 deg
   and the turn goes on to 270 deg. *)
let test_hidden_north_at_start_nudges _ =
  let steps, pushes =
    fake_game_steps
      ([ None; None; None; None; None ]
      @ [ Some (north_angle_of_deg 10.); Some (north_angle_of_deg 270.) ])
  in
  let res = CT.face steps ~heading_deg:270. in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that !pushes (equal_to 2)

let () =
  run_test_tt_main
    ("Sv_autostory.Camera_turn"
    >::: [
           "retries transient unreadable frames"
           >:: test_retries_transient_unread;
           "fails with direction_unread after consecutive misses"
           >:: test_fails_when_persistently_unread;
           "a north hidden right after a push has arrived"
           >:: test_hidden_north_after_push_arrives;
           "a north hidden from the start is nudged into view"
           >:: test_hidden_north_at_start_nudges;
           "a north still hidden after the nudge is waited for"
           >:: test_hidden_north_waits_for_an_icon_to_move;
           "a north the waits do not uncover is read from the map"
           >:: test_hidden_north_read_from_the_map;
         ])
