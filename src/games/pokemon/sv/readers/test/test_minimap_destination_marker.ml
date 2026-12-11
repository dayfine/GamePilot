(* Minimap_destination_marker on run frames (images/minimap-destination-marker):
   five 1080p failure frames and four 640-wide run frames, redacted to the
   minimap. Six show the destination marker: on the rim beside the story's
   objective marker, under the radar's beam (the yellow matcher), on the rim
   behind the player, in Glaseado's plaza beside a Pokémon Center and the
   objective marker, over brown ground. Three show none: the objective marker
   alone (orange read 97, yellow 68), and a Pokémon's orange body filling the
   minimap's corner. Each frame's markers are listed; nothing else may be read.
   Shifted as another capture card might show them
   (fixtures/destination-marker.shifted.probes.jsonl, named <shift>/<frame>),
   a frame may lose its marker under the beam but reads nothing else. *)

open OUnit2
open Sv_readers

type marker = Minimap_destination_marker.marker = { x : float; y : float }

let read (probes : (string * Wire.probe_result) list) =
  Minimap_destination_marker.read { seq = 1; t_ms = 0.; probes }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

let expected =
  [
    ("objective-in-beam", [ (1618., 835.) ]);
    ("flag-in-beam", [ (1837., 802.) ]);
    ("flag-behind", [ (1693., 1029.) ]);
    ("glaseado-plaza", [ (1865., 957.) ]);
    ("orange-ground", [ (1876., 919.) ]);
    ("small-flag-behind", [ (1801., 1023.) ]);
    ("small-flag-in-beam", [ (1663., 784.) ]);
    ("small-objective-only", []);
    ("small-pokemon-close", []);
  ]

(* A read centre this close to a listed one is that marker. *)
let near_px = 6.

let near (ex, ey) { x; y } =
  Float.abs (x -. ex) <= near_px && Float.abs (y -. ey) <= near_px

let show markers =
  String.concat " "
    (List.map (fun m -> Printf.sprintf "(%.0f, %.0f)" m.x m.y) markers)

let frames = fixture "destination-marker"
let shifted = fixture "destination-marker.shifted"
let shifts = 9
let count_is n list _ = assert_equal ~printer:string_of_int n (List.length list)

let assert_reads ~lossy path probes =
  let markers = read probes in
  let listed = List.assoc (frame_name path) expected in
  let found c = List.exists (near c) markers in
  if not lossy then
    List.iter
      (fun c ->
        assert_bool
          (Printf.sprintf "no marker at (%.0f, %.0f): %s" (fst c) (snd c)
             (show markers))
          (found c))
      listed;
  List.iter
    (fun m ->
      assert_bool
        (Printf.sprintf "a marker read at (%.0f, %.0f) is none" m.x m.y)
        (List.exists (fun c -> near c m) listed))
    markers

let case ~lossy (path, probes) =
  path >:: fun _ -> assert_reads ~lossy path probes

let present_matches_read _ =
  List.iter
    (fun (path, probes) ->
      assert_equal ~printer:string_of_bool
        (List.assoc (frame_name path) expected <> [])
        (Minimap_destination_marker.present { seq = 1; t_ms = 0.; probes }))
    frames

let missing_probes _ = assert_equal [] (read [])

let () =
  run_test_tt_main
    ("SV minimap destination marker"
    >::: [
           "every frame has an expectation"
           >:: count_is (List.length expected) frames;
           "every frame shifted 9 ways"
           >:: count_is (shifts * List.length expected) shifted;
           "present is whether a marker is listed" >:: present_matches_read;
           "no probes, no marker" >:: missing_probes;
         ]
         @ List.map (case ~lossy:false) frames
         @ List.map (case ~lossy:true) shifted)
