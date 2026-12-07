(* Map_pokecenter_icons on frames of the map (images/pokecenter-icons): two
   1080p failure frames after a long fly's pulses, A's menu open (in the second
   the menu hides the target Center), the same flies' 640-wide run frames just
   before A, a 640-wide frame with the cursor on a Center, and a 640-wide frame
   with a red Tera Raid star. Each frame's Centers are listed: those every read
   must find, and those a blurred 640-wide frame may lose. Shifted as another
   capture card might show them (fixtures/pokecenter-icons.shifted.probes.jsonl,
   named <shift>/<frame>), the 1080p frames read the same; the 640-wide ones
   may lose a Center but read nothing else. *)

open OUnit2
open Matchers
open Sv_readers

type icon = Map_pokecenter_icons.icon = { x : float; y : float }

let read (probes : (string * Wire.probe_result) list) =
  Map_pokecenter_icons.read { seq = 1; t_ms = 0.; probes }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

type centres = { must : (float * float) list; may : (float * float) list }

let expected =
  [
    ( "off-east-menu",
      { must = [ (1568., 380.); (629., 417.); (1040., 461.) ]; may = [] } );
    ("off-south-menu", { must = [ (1538., 620.); (599., 656.) ]; may = [] });
    ( "off-east-small",
      { must = [ (1567., 381.); (630., 417.); (1039., 462.) ]; may = [] } );
    ( "off-south-small",
      { must = [ (1009., 702.); (1537., 621.) ]; may = [ (598., 654.) ] } );
    ("on-icon-small", { must = [ (966., 531.) ]; may = [ (1376., 577.) ] });
    ("tera-raid-small", { must = []; may = [] });
  ]

let full_size = [ "off-east-menu"; "off-south-menu" ]

(* A read centre this close to a listed one is that Center. *)
let near_px = 6.

let near (ex, ey) { x; y } =
  Float.abs (x -. ex) <= near_px && Float.abs (y -. ey) <= near_px

let show_icons icons =
  String.concat " "
    (List.map (fun i -> Printf.sprintf "(%.0f, %.0f)" i.x i.y) icons)

let frames = fixture "pokecenter-icons"
let shifted = fixture "pokecenter-icons.shifted"
let shifts = 9

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (shifts * List.length expected))

let assert_reads ~lossy path probes =
  let icons = read probes in
  let { must; may } = List.assoc (frame_name path) expected in
  let found c = List.exists (near c) icons in
  let listed i = List.exists (fun c -> near c i) (must @ may) in
  let wanted = if lossy then [] else must in
  List.iter
    (fun c ->
      assert_bool
        (Printf.sprintf "no icon at (%.0f, %.0f): %s" (fst c) (snd c)
           (show_icons icons))
        (found c))
    wanted;
  List.iter
    (fun i ->
      assert_bool
        (Printf.sprintf "an icon at (%.0f, %.0f) is no Center" i.x i.y)
        (listed i))
    icons

let case (path, probes) =
  path >:: fun _ -> assert_reads ~lossy:false path probes

let shifted_case (path, probes) =
  let lossy = not (List.mem (frame_name path) full_size) in
  path >:: fun _ -> assert_reads ~lossy path probes

let () =
  run_test_tt_main
    ("SV map Pokémon Center icons"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
         ]
         @ List.map case frames
         @ List.map shifted_case shifted)
