(* Synthetic Corridor_surface.reading and 160x40 Far_band inputs testing
   Sv_walk.Corridor_edges: floor sector walls, upper-mid dark wall asymmetry,
   open-side selection, and 1 Hz Far_band MAD stall difference. *)
open OUnit2
open Matchers
module Ce = Sv_walk.Corridor_edges
module Es = Sv_walk.Edge_sectors
module Cs = Sv_readers.Corridor_surface

let show_what = function
  | Es.Open -> "Open"
  | Es.Drop -> "Drop"
  | Es.Wall -> "Wall"

let make_fb f : Sv_readers.Gray_pgm.t =
  let width = 160 and height = 40 in
  let buf = Bytes.create (width * height) in
  for y = 0 to height - 1 do
    for x = 0 to width - 1 do
      Bytes.set buf ((y * width) + x) (Char.chr (f x y))
    done
  done;
  { width; height; pixels = Bytes.unsafe_to_string buf }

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

let test_far_band_wall_left_steers_right _ =
  let fb = make_fb (fun x _ -> if x < 55 then 40 else if x < 105 then 90 else 170) in
  assert_that (Ce.far_band_open_side fb) (equal_to ~printer:string_of_float 1.);
  assert_that (Ce.far_band_rocks fb <> []) (equal_to ~printer:string_of_bool true)

let test_far_band_centered_no_wall _ =
  let fb = make_fb (fun x _ -> if x >= 55 && x < 105 then 170 else 130) in
  assert_that (List.length (Ce.far_band_rocks fb)) (equal_to ~printer:string_of_int 0)

let test_far_band_mad _ =
  let a = make_fb (fun _ _ -> 100) in
  let b = make_fb (fun _ _ -> 101) in
  let c = make_fb (fun _ _ -> 120) in
  assert_that (Ce.far_band_mad a b < 1.5) (equal_to ~printer:string_of_bool true);
  assert_that (Ce.far_band_mad a c > 15.) (equal_to ~printer:string_of_bool true)

let test_relative_left_wall_detected _ =
  (* Frame #62 of 20.10-t20: open blue archway centre/right, rock wall left *)
  let r = { Cs.left = 0.26; centre = 0.34; right = 0.43 } in
  let e = Ce.edge_sectors r in
  assert_that e.left.what (equal_to ~printer:show_what Es.Wall);
  assert_that e.centre.what (equal_to ~printer:show_what Es.Open);
  assert_that e.right.what (equal_to ~printer:show_what Es.Open)

let test_both_open_no_relative_wall _ =
  (* Both sides >= 0.30 (open): 0.40 vs 0.60 must NOT flag a false wall *)
  let r = { Cs.left = 0.40; centre = 0.55; right = 0.60 } in
  let e = Ce.edge_sectors r in
  assert_that e.left.what (equal_to ~printer:show_what Es.Open);
  assert_that e.centre.what (equal_to ~printer:show_what Es.Open);
  assert_that e.right.what (equal_to ~printer:show_what Es.Open)

let () =
  run_test_tt_main
    ("Corridor_edges"
    >::: [
           "all_open" >:: test_all_open;
           "right_wall_detected" >:: test_right_wall_detected;
           "relative_left_wall_detected" >:: test_relative_left_wall_detected;
           "both_open_no_relative_wall" >:: test_both_open_no_relative_wall;
           "all_dark_ignored" >:: test_all_dark_ignored;
           "far_band_wall_left_steers_right" >:: test_far_band_wall_left_steers_right;
           "far_band_centered_no_wall" >:: test_far_band_centered_no_wall;
           "far_band_mad" >:: test_far_band_mad;
         ])
