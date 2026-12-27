(* Sv_walk.Ground_flow: the two motion probes beside the player, and what their
   results are to Visual_stall. *)
open OUnit2
open Matchers
module Flow = Sv_walk.Ground_flow
module Stall = Sv_avoid.Visual_stall

let near = float_equal ~epsilon:1e-6

let result ?(dt_ms = 200.) speed response : Wire.probe_result =
  Motion_flow
    {
      dx = speed;
      dy = 0.;
      speed;
      div = 0.;
      response;
      coherence = 1.;
      dt_ms;
      cells = None;
    }

let box x y w h =
  all_of
    [
      field (fun (b : Wire.box) -> b.x) (near x);
      field (fun (b : Wire.box) -> b.y) (near y);
      field (fun (b : Wire.box) -> b.w) (near w);
      field (fun (b : Wire.box) -> b.h) (near h);
    ]

(* The picture may be a part of the frame: the boxes are of the picture. *)
let beside_the_player _ =
  let picture : Wire.box = { x = 0.1; y = 0.2; w = 0.5; h = 0.8 } in
  let boxes =
    List.map (fun (p : Wire.probe_spec) -> p.box) (Flow.probes ~picture)
  in
  assert_that boxes
    (elements_are [ box 0.16 0.664 0.13 0.24; box 0.41 0.664 0.13 0.192 ])

(* A third of the size, and at least 180 ms from one picture to the next. *)
let pictures_compared _ =
  let of_probe (p : Wire.probe_spec) =
    Option.map
      (fun (f : Wire.Motion_flow.params) -> (f.scale, f.min_dt_ms))
      p.motion_flow
  in
  let probes = Flow.probes ~picture:{ x = 0.; y = 0.; w = 1.; h = 1. } in
  assert_that (List.map of_probe probes)
    (elements_are
       (List.map
          (fun _ -> is_some_and (pair (near 0.33) (near 180.)))
          [ `Left; `Right ]))

let ids =
  List.map
    (fun (p : Wire.probe_spec) -> p.id)
    (Flow.probes ~picture:{ x = 0.; y = 0.; w = 1.; h = 1. })

let read results : Stall.bands =
  Flow.bands { seq = 1; t_ms = 0.; probes = List.combine ids results }

let band speed response =
  is_some_and
    (all_of
       [
         field (fun (b : Stall.band) -> b.speed_per_s) (near speed);
         field (fun (b : Stall.band) -> b.response) (near response);
       ])

(* A probe's speed is over the time between its two pictures. *)
let pictures_a_second _ =
  let bands = read [ result ~dt_ms:32. 0.0064 0.65; result 0.002 0.8 ] in
  assert_that bands.left (band 0.2 0.65);
  assert_that bands.right (band 0.01 0.8)

let no_reading_yet _ =
  let bands = read [ result ~dt_ms:0. 0. 0.; result 0.002 0.8 ] in
  assert_that bands.left is_none;
  assert_that bands.right (band 0.01 0.8);
  assert_that
    (Flow.bands { seq = 1; t_ms = 0.; probes = [] })
    (equal_to ~printer:Stall.text Stall.unread)

let () =
  run_test_tt_main
    ("Sv_walk.Ground_flow"
    >::: [
           "beside the player" >:: beside_the_player;
           "pictures compared" >:: pictures_compared;
           "pictures a second" >:: pictures_a_second;
           "no reading yet" >:: no_reading_yet;
         ])
