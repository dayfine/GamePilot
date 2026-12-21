(* Synthetic Corridor_surface.reading inputs testing Sv_walk.Corridor_edges:
   open corridors emit no walls, a dropped side sector while another is open
   becomes a Wall obstacle, and all-dark frames emit no false walls. *)
open OUnit2
open Matchers
module Ce = Sv_walk.Corridor_edges
module Es = Sv_walk.Edge_sectors
module Cs = Sv_readers.Corridor_surface

let show_what = function
  | Es.Open -> "Open"
  | Es.Drop -> "Drop"
  | Es.Wall -> "Wall"

let test_all_open _ =
  let r = { Cs.left = 0.6; centre = 0.7; right = 0.5 } in
  let e = Ce.edge_sectors r in
  assert_that e.left.what (equal_to ~printer:show_what Es.Open);
  assert_that e.centre.what (equal_to ~printer:show_what Es.Open);
  assert_that e.right.what (equal_to ~printer:show_what Es.Open);
  assert_that (List.length (Ce.rocks r)) (equal_to ~printer:string_of_int 0)

let test_right_wall_detected _ =
  let r = { Cs.left = 0.65; centre = 0.55; right = 0.05 } in
  let e = Ce.edge_sectors r in
  assert_that e.left.what (equal_to ~printer:show_what Es.Open);
  assert_that e.centre.what (equal_to ~printer:show_what Es.Open);
  assert_that e.right.what (equal_to ~printer:show_what Es.Wall);
  assert_that (Ce.rocks r <> []) (equal_to ~printer:string_of_bool true)

let test_all_dark_ignored _ =
  let r = { Cs.left = 0.0; centre = 0.0; right = 0.0 } in
  assert_that (List.length (Ce.rocks r)) (equal_to ~printer:string_of_int 0)

let () =
  run_test_tt_main
    ("Corridor_edges"
    >::: [
           "all_open" >:: test_all_open;
           "right_wall_detected" >:: test_right_wall_detected;
           "all_dark_ignored" >:: test_all_dark_ignored;
         ])
