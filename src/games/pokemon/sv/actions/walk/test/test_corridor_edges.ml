open OUnit2
module Ce = Sv_walk.Corridor_edges
module Es = Sv_walk.Edge_sectors
module Cs = Sv_readers.Corridor_surface

let test_all_open _ =
  let e = Ce.edge_sectors { Cs.left = 0.6; centre = 0.7; right = 0.5 } in
  assert_equal Es.Open e.left.what;
  assert_equal Es.Open e.centre.what;
  assert_equal Es.Open e.right.what;
  assert_equal [] (Ce.rocks { Cs.left = 0.6; centre = 0.7; right = 0.5 })

let test_right_wall_detected _ =
  let r = { Cs.left = 0.65; centre = 0.55; right = 0.05 } in
  let e = Ce.edge_sectors r in
  assert_equal Es.Open e.left.what;
  assert_equal Es.Open e.centre.what;
  assert_equal Es.Wall e.right.what;
  assert_bool "produces obstacle rocks" (Ce.rocks r <> [])

let test_all_dark_ignored _ =
  (* Loading screen or cutscene where no sector is open: emits no false walls *)
  let r = { Cs.left = 0.0; centre = 0.0; right = 0.0 } in
  assert_equal [] (Ce.rocks r)

let () =
  run_test_tt_main
    ("Corridor_edges"
    >::: [
           "all_open" >:: test_all_open;
           "right_wall_detected" >:: test_right_wall_detected;
           "all_dark_ignored" >:: test_all_dark_ignored;
         ])
