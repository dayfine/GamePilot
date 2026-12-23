(* Sv_readers.Corridor_surface over real Area Zero frames (console A, Scarlet
   and Violet, grass plateau/ramp, rock trail, blue cave stone, and a loading
   screen), each also shifted nine ways as another capture card might show it,
   plus synthetic core.find@1 frames for probe construction and surface-name
   round-trips. *)
open OUnit2
open Matchers
module Cs = Sv_readers.Corridor_surface

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)
let frames = fixture "corridor-surface"
let shifted = fixture "corridor-surface.shifted"
let shifts = 9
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

let expected =
  [
    ("grass-plateau", Some Cs.Grass);
    ("grass-ramp", Some Cs.Grass);
    ("rock-trail-ramp", Some Cs.Rock_trail);
    ("cave-stone-tunnel", Some Cs.Cave_stone);
    ("cave-stone-cavern", Some Cs.Cave_stone);
    ("none-loading-black", None);
  ]

let surfaces = [ Cs.Grass; Cs.Rock_trail; Cs.Cave_stone ]

let frame_case (path, probes) =
  path >:: fun _ ->
  let want = List.assoc (frame_name path) expected in
  let m = frame probes in
  List.iter
    (fun s ->
      let got = Cs.ahead_present (Cs.read s m) in
      let exp = want = Some s in
      assert_that got (equal_to ~printer:string_of_bool exp))
    surfaces

let every_frame_expected _ =
  let every = List.length expected in
  assert_that (List.length frames) (equal_to ~printer:string_of_int every);
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (shifts * every))

let test_probes_count _ =
  List.iter
    (fun s ->
      assert_that
        (List.length (Cs.probes ~picture:native s))
        (equal_to ~printer:string_of_int 3))
    surfaces

let test_surface_names _ =
  List.iter
    (fun s ->
      assert_that
        (Cs.surface_of_string (Cs.surface_to_string s))
        (equal_to (Some s)))
    surfaces;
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
           "every frame has an expectation" >:: every_frame_expected;
           "frames" >::: List.map frame_case frames;
           "shifted frames" >::: List.map frame_case shifted;
           "probes_count" >:: test_probes_count;
           "surface_names" >:: test_surface_names;
           "read_and_ahead" >:: test_read_and_ahead;
         ])
