(* Sv_walk_live.Huts_ahead on made-up pictures: grass up to one level edge, with
   two panels of a hut on it. *)

open OUnit2
open Matchers
module Ahead = Sv_walk_live.Huts_ahead

let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let shot t_ms probes : Effects.measurements =
  { seq = int_of_float t_ms; t_ms; probes }

let grass = Huts_in_a_picture.grass ~picture ()

(* A race that begins after a picture of the grass at 0 ms. *)
let race = Ahead.(begins (look none ~camera:0. (shot 0. grass)))

(* Huts so far right of a camera that looks this way. *)
let sees t (t_ms, camera, right) =
  Ahead.look t ~camera (shot t_ms (grass @ Huts_in_a_picture.huts ~right ()))

let last sights = Ahead.last (List.fold_left sees race sights)

let seen_at ~heading ~at_ms =
  is_some_and (fun (sight : Sv_walk_live.Landmark_sight.t) ->
      assert_that
        (Sv_walk_live.Landmark_sight.middle sight)
        (float_equal ~epsilon:0.2 heading);
      assert_that sight.at_ms (float_equal ~epsilon:0. at_ms))

let test_two_readings_agree _ =
  assert_that (last [ (200., 30., 10.) ]) is_none;
  assert_that
    (last [ (200., 30., 10.); (400., 30., 12.) ])
    (seen_at ~heading:42. ~at_ms:400.)

(* From the left panel's left edge to the right one's right edge. *)
let test_its_edges_are_the_panels' _ =
  let close = float_equal ~epsilon:0.1 in
  assert_that
    (last [ (200., 30., 0.); (400., 30., 0.) ])
    (is_some_and (fun (sight : Sv_walk_live.Landmark_sight.t) ->
         assert_that (sight.left, sight.right)
           (pair (close 25.46) (close 34.54))))

let test_the_camera_turns_between _ =
  assert_that
    (last [ (200., 175., 3.); (400., -170., -8.) ])
    (seen_at ~heading:(-178.) ~at_ms:400.);
  assert_that (last [ (200., 30., 10.); (400., 45., 10.) ]) is_none

let test_an_odd_reading_is_no_sight _ =
  let sights = [ (200., 0., 10.); (400., 0., 10.); (600., 0., -20.) ] in
  assert_that (last sights) (seen_at ~heading:10. ~at_ms:400.);
  assert_that
    (last (sights @ [ (800., 0., -20.) ]))
    (seen_at ~heading:(-20.) ~at_ms:800.)

let test_readings_far_apart _ =
  assert_that
    (last [ (200., 0., 10.); (850., 0., 10.) ])
    (seen_at ~heading:10. ~at_ms:850.);
  assert_that (last [ (200., 0., 10.); (950., 0., 10.) ]) is_none

let test_an_old_edge _ =
  assert_that
    (last [ (1_000., 0., 10.); (1_200., 0., 10.) ])
    (seen_at ~heading:10. ~at_ms:1_200.);
  assert_that (last [ (1_200., 0., 10.); (1_300., 0., 10.) ]) is_none

(* Huts stand on their own picture's edge when the camera has tilted since the
   race's, and on the race's when half the lawn lies in shade and hides it. *)
let test_either_edge _ =
  let lower = 150. in
  let usual = Huts_in_a_picture.huts ~right:10. () in
  let huts = Huts_in_a_picture.huts ~lower ~right:10. () in
  let moved = Huts_in_a_picture.grass ~lower ~picture () in
  let after probes =
    let see t at_ms = Ahead.look t ~camera:0. (shot at_ms probes) in
    Ahead.last (List.fold_left see race [ 200.; 400. ])
  in
  assert_that (after (moved @ huts)) (seen_at ~heading:10. ~at_ms:400.);
  assert_that (after (grass @ huts)) is_none;
  assert_that (after huts) is_none;
  assert_that (after (moved @ usual)) (seen_at ~heading:10. ~at_ms:400.);
  assert_that (after usual) (seen_at ~heading:10. ~at_ms:400.)

let ids = List.map (fun (p : Wire.probe_spec) -> p.id)
let asked t = ids (Ahead.probes t ~picture)
let looks_for_huts t = List.mem Sv_readers.Station_huts.probe_id (asked t)
let looked_for expected = equal_to ~printer:string_of_bool expected

(* The edge stays the one of the race's start. *)
let test_the_edge_of_the_race_before _ =
  let during = Ahead.(look none ~camera:0. (shot 0. grass)) in
  assert_that (asked Ahead.none)
    (elements_are
       (List.map equal_to (ids (Sv_readers.Grass_edge.line_probes ~picture))));
  assert_that (looks_for_huts during) (looked_for false);
  assert_that (looks_for_huts (Ahead.begins during)) (looked_for true);
  assert_that
    (Ahead.last
       (List.fold_left sees during [ (200., 0., 10.); (400., 0., 10.) ]))
    is_none

let () =
  run_test_tt_main
    ("the huts ahead of a run"
    >::: [
           "two readings agree" >:: test_two_readings_agree;
           "its edges are the panels'" >:: test_its_edges_are_the_panels';
           "the camera turns between" >:: test_the_camera_turns_between;
           "an odd reading is no sight" >:: test_an_odd_reading_is_no_sight;
           "readings far apart" >:: test_readings_far_apart;
           "an old edge" >:: test_an_old_edge;
           "either picture's edge" >:: test_either_edge;
           "the edge of the race before" >:: test_the_edge_of_the_race_before;
         ])
