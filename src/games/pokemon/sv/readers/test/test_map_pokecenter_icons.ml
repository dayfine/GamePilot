(* Map_pokecenter_icons on frames of the map (images/pokecenter-icons): two
   1080p failure frames after a long fly's pulses, A's menu open (in the second
   the menu hides the target Center), the same flies' 640-wide run frames just
   before A, a 640-wide frame with the cursor on a Center, and a 640-wide frame
   with a red Tera Raid star; and from console A's 12.01 and 11.01 runs of
   2026-12-11 (Violet, English): 12.01 testing-35's 1080p failure frame, its
   target Center 138 px east and 71 px north of the cursor (far-off-menu), 12.01
   testing-32's cursor out at sea with no icon (at-sea-small), 11.01
   testing-43's cursor on Glaseado Gym, whose card hides the Center beside it
   (gym-card-small), and 10.03 testing-8's map zoomed out one step
   (zoomed-out-menu-small). Each frame's Centers are listed: those every read
   must find, and those a blurred 640-wide frame may lose. Shifted as another
   capture card might show them (fixtures/pokecenter-icons.shifted.probes.jsonl,
   named <shift>/<frame>), the 1080p frames read the same; the 640-wide ones
   may lose a Center but read nothing else.

   And the readings console A's daemon took live at 1080p, at the first read
   after a fly's pulses (fixtures/pokecenter-icons-wire.probes.jsonl, cut from
   the runs' wire logs, named <run>-<t_ms>): 12.01's target Center 36 to 138 px
   off and none at sea, 11.01 testing-34's 130 px east, none under Glaseado and
   Montenevera Gym's cards (the half Center by Glaseado's is no icon), and
   11.03's pairs of Centers, Cascarrafa's two far off in testing-13. *)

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
    ("far-off-menu", { must = [ (1375., 326.) ]; may = [] });
    ("at-sea-small", { must = []; may = [] });
    ("gym-card-small", { must = []; may = [] });
    ( "zoomed-out-menu-small",
      {
        must = [ (681., 326.); (664., 531.); (1478., 693.) ];
        may = [ (1440., 315.) ];
      } );
  ]

let wire_expected =
  [
    ("12.01-ride-towards-alfornada-testing-31-36916", [ (1146., 543.5) ]);
    ("12.01-ride-towards-alfornada-testing-33-85512", [ (1067.5, 362.5) ]);
    ("12.01-ride-towards-alfornada-testing-34-87436", [ (1345., 356.) ]);
    ("12.01-ride-towards-alfornada-testing-35-87572", [ (1375., 326.) ]);
    ("12.01-ride-towards-alfornada-testing-32-35855", []);
    ("11.01-ride-to-glaseado-gym-testing-34-22033", [ (1350., 480.5) ]);
    ("11.01-ride-to-glaseado-gym-testing-43-76519", []);
    ("10.01-montenevera-gym-reception-testing-1-11002", []);
    ( "11.03-glaseado-gym-test-testing-13-77007",
      [ (1400.5, 431.5); (1366., 670.) ] );
    ("11.03-glaseado-gym-test-testing-1-21258", [ (432., 533.); (1121., 549.5) ]);
  ]

let full_size = [ "off-east-menu"; "off-south-menu"; "far-off-menu" ]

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
let wire = fixture "pokecenter-icons-wire"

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

let every_wire_reading_expected _ =
  assert_that (List.length wire)
    (equal_to ~printer:string_of_int (List.length wire_expected))

(* The live readings: exactly the listed Centers, each within 6 px. *)
let wire_case (name, probes) =
  name >:: fun _ ->
  let icons = read probes in
  let centres = List.assoc name wire_expected in
  assert_that (List.length icons)
    (equal_to ~printer:string_of_int (List.length centres));
  List.iter
    (fun c ->
      assert_bool
        (Printf.sprintf "no icon at (%.0f, %.0f): %s" (fst c) (snd c)
           (show_icons icons))
        (List.exists (near c) icons))
    centres

let () =
  run_test_tt_main
    ("SV map Pokémon Center icons"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "every live reading has an expectation"
           >:: every_wire_reading_expected;
         ]
         @ List.map case frames
         @ List.map shifted_case shifted
         @ List.map wire_case wire)
