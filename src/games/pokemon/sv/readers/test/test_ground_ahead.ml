(* Sv_readers.Ground_ahead over hand-made blob results: how each cell's
   not-grass share is summed from its blobs. No real frames yet: the reader's
   colour ranges were set on Area Zero run frames on the monolith (#1769), and
   its frame fixtures come with the walk that reads it. *)
open OUnit2
open Matchers
module Ground_ahead = Sv_readers.Ground_ahead

let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let blob ~fill (w, h) : Wire.Blob_find.blob =
  {
    filter = 0;
    x = 0.;
    y = 0.;
    w;
    h;
    fill;
    stray = None;
    score = None;
    overlap = None;
    ground = None;
  }

let read cells =
  Ground_ahead.read
    (measurements
       (List.map
          (fun (id, blobs) -> ("sv.ground_ahead." ^ id, Wire.Find { blobs }))
          cells))

let share = equal_to ~printer:string_of_float
let near_cell = 220. *. 210.
let far_cell = 220. *. 250.

let one_probe_per_cell _ =
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  assert_that
    (List.length (Ground_ahead.probes ~picture))
    (equal_to ~printer:string_of_int (2 * Ground_ahead.columns))

let no_results_read_grass _ =
  let t = read [] in
  assert_that (Array.to_list t.near) (equal_to [ 0.; 0.; 0.; 0.; 0. ]);
  assert_that (Array.to_list t.far) (equal_to [ 0.; 0.; 0.; 0.; 0. ])

(* Half the straight-ahead near cell is rock: two blobs of a quarter each. *)
let blobs_add_up_in_their_cell _ =
  let quarter = blob ~fill:0.5 (220., 105.) in
  let t = read [ ("near.2", [ quarter; quarter ]) ] in
  assert_that t.near.(2) (share 0.5);
  assert_that t.near.(1) (share 0.);
  assert_that t.far.(2) (share 0.)

(* The far row's cells are taller, so the same pixels are a smaller share. *)
let far_cells_are_taller _ =
  let pixels = blob ~fill:1. (220., 125.) in
  let t = read [ ("far.0", [ pixels ]); ("near.4", [ pixels ]) ] in
  assert_that t.far.(0) (share (220. *. 125. /. far_cell));
  assert_that t.near.(4) (share (220. *. 125. /. near_cell))

let a_full_cell_caps_at_one _ =
  let t = read [ ("near.0", [ blob ~fill:1. (400., 400.) ]) ] in
  assert_that t.near.(0) (share 1.)

let () =
  run_test_tt_main
    ("Ground_ahead"
    >::: [
           "one probe per cell" >:: one_probe_per_cell;
           "no results read as grass" >:: no_results_read_grass;
           "blobs add up in their cell" >:: blobs_add_up_in_their_cell;
           "the far row's cells are taller" >:: far_cells_are_taller;
           "a full cell caps at one" >:: a_full_cell_caps_at_one;
         ])
