(* Synthetic core.find@1 measurement frames testing Sv_readers.Corridor_surface:
   probe construction per surface, string round-trips, pixel-share normalization
   across the three lower walking-camera sectors, and ahead_present gating. *)
open OUnit2
open Matchers
module Cs = Sv_readers.Corridor_surface

let native : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let blob w h : Wire.Blob_find.blob =
  {
    x = 0.;
    y = 0.;
    w;
    h;
    fill = 1.;
    filter = 0;
    stray = Some 0.;
    score = None;
    overlap = None;
    ground = None;
  }

let frame probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let test_probes_count _ =
  assert_that
    (List.length (Cs.probes ~picture:native Cs.Grass))
    (equal_to ~printer:string_of_int 3);
  assert_that
    (List.length (Cs.probes ~picture:native Cs.Rock_trail))
    (equal_to ~printer:string_of_int 3);
  assert_that
    (List.length (Cs.probes ~picture:native Cs.Cave_stone))
    (equal_to ~printer:string_of_int 3)

let test_surface_names _ =
  List.iter
    (fun s ->
      assert_that
        (Cs.surface_of_string (Cs.surface_to_string s))
        (equal_to (Some s)))
    [ Cs.Grass; Cs.Rock_trail; Cs.Cave_stone ];
  assert_that (Cs.surface_of_string "lava") (equal_to None)

let test_read_and_ahead _ =
  (* Sector area is 538 * 378 = 203364; 100000 px is ~0.49 *)
  let f =
    frame
      [
        ("sv.corridor_surface.grass.left", Wire.Find { blobs = [] });
        ( "sv.corridor_surface.grass.centre",
          Wire.Find { blobs = [ blob 500. 200. ] } );
        ( "sv.corridor_surface.grass.right",
          Wire.Find { blobs = [ blob 100. 100. ] } );
      ]
  in
  let r = Cs.read Cs.Grass f in
  assert_that r.left (equal_to ~printer:string_of_float 0.);
  assert_that (r.centre > 0.45 && r.centre < 0.55) (equal_to true);
  assert_that (r.right > 0.04 && r.right < 0.06) (equal_to true);
  assert_that (Cs.ahead_present r) (equal_to true);
  assert_that (Cs.ahead_present (Cs.read Cs.Rock_trail f)) (equal_to false)

let () =
  run_test_tt_main
    ("Corridor_surface"
    >::: [
           "probes_count" >:: test_probes_count;
           "surface_names" >:: test_surface_names;
           "read_and_ahead" >:: test_read_and_ahead;
         ])
