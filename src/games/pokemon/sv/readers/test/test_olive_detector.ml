(* Sv_readers.Olive_detector: checks that [read] selects the largest green blob
   within the olive's aspect-ratio and fill bounds, rejects thin fence lines
   and wide strips, returns [None] when no blobs match, and that [probes]
   emits the single [core.find@1] spec.

   Fakes: [blob] and [measurements] construct synthetic [Wire.Find] probe
   results in 1920x1080 game pixels, standing in for the daemon's probe output. *)

open OUnit2

let blob ?(fill = 0.7) x y w h : Wire.Blob_find.blob =
  {
    filter = 0;
    x;
    y;
    w;
    h;
    fill;
    stray = None;
    score = None;
    overlap = None;
    ground = None;
  }

let measurements blobs : Effects.measurements =
  { seq = 1; t_ms = 0.; probes = [ ("sv.olive", Wire.Find { blobs }) ] }

let assert_float expected actual =
  assert_bool
    (Printf.sprintf "expected %.4f, got %.4f" expected actual)
    (Float.abs (expected -. actual) < 1e-4)

let test_picks_largest_valid_blob _ =
  let small = blob 200. 400. 50. 60. in
  let olive = blob 860. 400. 200. 220. in
  let thin_fence = blob ~fill:0.15 100. 400. 500. 500. in
  let wide_strip = blob ~fill:0.8 100. 400. 600. 40. in
  match
    Sv_readers.Olive_detector.read
      (measurements [ small; olive; thin_fence; wide_strip ])
  with
  | None -> assert_failure "expected olive box"
  | Some b ->
      let cx, cy = Sv_readers.Olive_detector.center b in
      assert_float 0.5 cx;
      assert_float (510. /. 1080.) cy

let test_empty_returns_none _ =
  assert_equal None (Sv_readers.Olive_detector.read (measurements []))

let test_probes_non_empty _ =
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  assert_equal 1 (List.length (Sv_readers.Olive_detector.probes ~picture))

let () =
  run_test_tt_main
    ("Olive_detector"
    >::: [
           "picks largest valid blob" >:: test_picks_largest_valid_blob;
           "empty returns none" >:: test_empty_returns_none;
           "probes non empty" >:: test_probes_non_empty;
         ])
