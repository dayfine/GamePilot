(* Map_pokecenter_icons on every Map app scene frame (scenes/map_app, probed
   into fixtures/scenes.probes.jsonl) and its 9 colour shifts
   (fixtures/map_app.shifted.probes.jsonl): each frame's Centers are listed —
   those every read must find, and those a blurred 640-wide frame may lose.
   Shifted as another capture card might show them, the 1080p frames read the
   same; the 640-wide ones may lose a Center but read nothing else.

   And the readings console A's daemon took live at 1080p, at the first read
   after a fly's pulses (fixtures/pokecenter-icons-wire.probes.jsonl, cut from
   the runs' wire logs, named <run>-<t_ms>): 12.01's target Center 36 to 138 px
   off and none at sea, 11.01 testing-34's 130 px east, none under Glaseado and
   Montenevera Gym's cards (the half Center by Glaseado's is no icon), and
   11.03's pairs of Centers, Cascarrafa's two far off in testing-13. *)

open OUnit2
open Matchers
open Sv_readers
module Scenes = Reader_test_scenes

type icon = Map_pokecenter_icons.icon = { x : float; y : float }

let read (probes : (string * Wire.probe_result) list) =
  Map_pokecenter_icons.read { seq = 1; t_ms = 0.; probes }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

type centres = { must : (float * float) list; may : (float * float) list }

let none = { must = []; may = [] }

let expected : (string * centres) list =
  [
    ("arena-small", none);
    ("at-sea-small", none);
    ("blueberry-open", none);
    ("center-wing-small", { must = [ (1425., 633.) ]; may = [] });
    ( "clear-destination-zh-Hant",
      { must = [ (910., 446.); (1164., 468.); (1618., 602.) ]; may = [] } );
    ("far-off-menu", { must = [ (1375., 326.) ]; may = [] });
    ("fly-menu-zh-Hant-small", { must = [ (867., 704.) ]; may = [] });
    ("gym-card-small", none);
    ("kitakami-anchor", none);
    ("kitakami-fly-prompt-mossui", none);
    ("map-fixed", none);
    ("map-fixed-zh-Hant", none);
    ("map-place-menu", { must = [ (429., 314.) ]; may = [] });
    ("map-rotating", { must = [ (429., 314.) ]; may = [] });
    ("map-rotating-zh-Hant", { must = [ (1512., 496.) ]; may = [] });
    ("map-switch-tutorial", none);
    ("map-tutorial-page-1", none);
    ("map-tutorial-page-4", none);
    ( "off-east-menu",
      { must = [ (1568., 380.); (629., 417.); (1040., 461.) ]; may = [] } );
    ( "off-east-small",
      { must = [ (1567., 381.); (630., 417.); (1039., 462.) ]; may = [] } );
    ("off-south-menu", { must = [ (1538., 620.); (599., 656.) ]; may = [] });
    ( "off-south-small",
      { must = [ (1009., 702.); (1537., 621.) ]; may = [ (598., 654.) ] } );
    ("on-icon-small", { must = [ (966., 531.) ]; may = [ (1376., 577.) ] });
    ("paldea-anchor", none);
    ("short-north-menu", { must = [ (416., 349.); (1362., 838.) ]; may = [] });
    ("short-west-menu", { must = [ (1332., 808.) ]; may = [] });
    ("tera-raid-small", none);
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

let is_small name = String.ends_with ~suffix:"-small" name

(* A read centre this close to a listed one is that Center. *)
let near_px = 6.

let near (ex, ey) { x; y } =
  Float.abs (x -. ex) <= near_px && Float.abs (y -. ey) <= near_px

let show_icons icons =
  String.concat " "
    (List.map (fun i -> Printf.sprintf "(%.0f, %.0f)" i.x i.y) icons)

let check_icons ~lossy { must; may } probes =
  let icons = read probes in
  let found c = List.exists (near c) icons in
  let listed i = List.exists (fun c -> near c i) (must @ may) in
  let wanted = if lossy then [] else must in
  let missing =
    List.filter_map
      (fun c ->
        if found c then None
        else
          Some
            (Printf.sprintf "no icon at (%.0f, %.0f): %s" (fst c) (snd c)
               (show_icons icons)))
      wanted
  in
  let extra =
    List.filter_map
      (fun i ->
        if listed i then None
        else
          Some (Printf.sprintf "an icon at (%.0f, %.0f) is no Center" i.x i.y))
      icons
  in
  match missing @ extra with
  | [] -> Ok ()
  | errs -> Error (String.concat "; " errs)

let load_scenes () =
  match Scenes.load_scenes "fixtures/scenes.probes.jsonl" with
  | Ok frames -> frames
  | Error msg -> assert_failure msg

let map_app_theme _ =
  let frames = load_scenes () in
  let check (frame : Scenes.scene_frame) want =
    check_icons ~lossy:false want frame.probes
  in
  match Scenes.check_theme ~theme:"map_app" ~frames ~expected ~check with
  | Ok () -> ()
  | Error errs ->
      assert_failure
        (String.concat "\n" (List.map Scenes.format_theme_error errs))

let shifted = fixture "map_app.shifted"
let shifts = 9
let wire = fixture "pokecenter-icons-wire"

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (shifts * List.length expected))

let shifted_case (path, probes) =
  let name = frame_name path in
  let lossy = is_small name in
  path >:: fun _ ->
  match List.assoc_opt name expected with
  | None -> assert_failure ("no expectation for " ^ name)
  | Some want -> (
      match check_icons ~lossy want probes with
      | Ok () -> ()
      | Error msg -> assert_failure msg)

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
           "map_app theme expectations" >:: map_app_theme;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "every live reading has an expectation"
           >:: every_wire_reading_expected;
         ]
         @ List.map shifted_case shifted
         @ List.map wire_case wire)
