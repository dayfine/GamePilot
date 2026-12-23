(* Sv_walk.Flee_reaim: after a fled battle the camera scans for the followed
   landmark in 45-degree turns and aligns it at its target, or the walk fails.
   The fake camera turns 0.09 degrees a ms of full tilt; the landmark shows
   within 30 degrees of the camera, 25 px a degree off its target. *)
open OUnit2
open Matchers
module Reaim = Sv_walk.Flee_reaim

let landmark : Camera_aim.landmark =
  {
    template = "area-zero-station-2-second-tree.png";
    area = { x = 0; y = 0; w = 1920; h = 600 };
    target_x = 900;
    tolerance_px = 40;
    matcher = Grey_ncc { min_score = 0.6; scales = [ 1.0 ] };
  }

let deg_per_ms = 0.09
let px_per_deg = 25.
let half_view_deg = 30.

type camera = {
  mutable heading : float;
  mutable holds : int list;  (** each turn's signed hold, newest first *)
  mutable stood : bool;
}

let wrap d =
  let d = Float.rem d 360. in
  if d > 180. then d -. 360. else if d < -180. then d +. 360. else d

(* The landmark stands at compass [bearing]; [None] keeps it out of sight. *)
let fake ~bearing ~heading =
  let cam = { heading; holds = []; stood = false } in
  let read_sightings () =
    match bearing with
    | None -> []
    | Some b ->
        let off = wrap (b -. cam.heading) in
        if Float.abs off > half_view_deg then []
        else
          [
            {
              Camera_aim.scale = 1.;
              left_px = landmark.target_x + int_of_float (off *. px_per_deg);
              width_px = 120;
              score = 0.8;
            };
          ]
  in
  let steps : Reaim.game_steps =
    {
      stand_still = (fun () -> cam.stood <- true);
      read_sightings;
      turn =
        (fun ~x ~hold_ms ->
          cam.holds <- int_of_float (x *. float_of_int hold_ms) :: cam.holds;
          cam.heading <- cam.heading +. (x *. float_of_int hold_ms *. deg_per_ms));
      failed =
        (fun code detail ->
          { Engine_run.Failure.code; detail; repeats = false });
      log = ignore;
    }
  in
  (cam, steps)

let scan_turns cam =
  List.length (List.filter (fun h -> h = Reaim.scan_turn_ms) cam.holds)

let aimed ~bearing cam =
  Float.abs (wrap (bearing -. cam.heading)) *. px_per_deg
  <= float_of_int landmark.tolerance_px

let run steps = Reaim.run steps Sv_rules.camera_tap_rate landmark

let in_view_at_once _ =
  let cam, steps = fake ~bearing:(Some 10.) ~heading:0. in
  assert_bool "aimed" (Result.is_ok (run steps));
  assert_bool "stood still first" cam.stood;
  assert_that (scan_turns cam) (equal_to ~printer:string_of_int 0);
  assert_bool "the landmark at its target" (aimed ~bearing:10. cam)

let found_after_turns _ =
  (* The battle left the camera 140 degrees left of the line: three 45-degree
     turns bring the landmark within the view. *)
  let cam, steps = fake ~bearing:(Some 140.) ~heading:0. in
  assert_bool "aimed" (Result.is_ok (run steps));
  assert_that (scan_turns cam) (equal_to ~printer:string_of_int 3);
  assert_bool "the landmark at its target" (aimed ~bearing:140. cam)

let never_found _ =
  let cam, steps = fake ~bearing:None ~heading:0. in
  match run steps with
  | Ok () -> assert_failure "aimed at a landmark never seen"
  | Error c ->
      assert_that c.code (equal_to ~printer:Fun.id "landmark_lost_after_flee");
      assert_that (scan_turns cam)
        (equal_to ~printer:string_of_int Reaim.most_scan_turns)

let () =
  run_test_tt_main
    ("sv flee re-aim"
    >::: [
           "landmark in view at once" >:: in_view_at_once;
           "landmark found after 3 turns" >:: found_after_turns;
           "landmark never found fails" >:: never_found;
         ])
