(* Map_region on every Map app scene frame (scenes/map_app, probed into
   fixtures/scenes.probes.jsonl) and its 9 colour shifts
   (fixtures/map_app.shifted.probes.jsonl): right after R into Paldea (the grey
   crater) and into Kitakami (the Crystal Pool), Blueberry's map, and every
   other Map app frame. *)

open OUnit2
open Matchers
open Sv_readers
module Scenes = Reader_test_scenes

type region = Map_region.t = Paldea | Kitakami | Blueberry [@@deriving show]

let show_read = [%show: region option]

let read (probes : (string * Wire.probe_result) list) =
  Map_region.read { seq = 1; t_ms = 0.; probes }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

let expected : (string * region option) list =
  [
    ("arena-small", None);
    (* Open sea reads as Blueberry's blue; Map_region runs only right after R. *)
    ("at-sea-small", Some Blueberry);
    ("blueberry-open", Some Blueberry);
    ("center-wing-small", None);
    ("clear-destination-zh-Hant", None);
    ("far-off-menu", None);
    ("fly-menu-zh-Hant-small", None);
    ("gym-card-small", None);
    ("kitakami-anchor", Some Kitakami);
    ("kitakami-fly-prompt-mossui", None);
    ("map-fixed", None);
    ("map-fixed-zh-Hant", None);
    ("map-place-menu", None);
    ("map-rotating", None);
    ("map-rotating-zh-Hant", None);
    ("map-switch-tutorial", None);
    ("map-tutorial-page-1", None);
    ("map-tutorial-page-4", None);
    ("off-east-menu", None);
    ("off-east-small", None);
    ("off-south-menu", None);
    ("off-south-small", None);
    ("on-icon-small", None);
    ("paldea-anchor", Some Paldea);
    ("short-north-menu", None);
    ("short-west-menu", None);
    ("tera-raid-small", None);
    (* White at both patches, as Kitakami's Crystal Pool, but a place's menu is
       open: the exit button is grey, so no map shows. *)
    ("zoomed-out-menu-small", None);
  ]

let load_scenes () =
  match Scenes.load_scenes "fixtures/scenes.probes.jsonl" with
  | Ok frames -> frames
  | Error msg -> assert_failure msg

let map_app_theme _ =
  let frames = load_scenes () in
  let check (frame : Scenes.scene_frame) want =
    let got = read frame.probes in
    if got = want then Ok ()
    else
      Error
        (Printf.sprintf "expected %s, got %s" (show_read want) (show_read got))
  in
  match Scenes.check_theme ~theme:"map_app" ~frames ~expected ~check with
  | Ok () -> ()
  | Error errs ->
      assert_failure
        (String.concat "\n" (List.map Scenes.format_theme_error errs))

let shifted = fixture "map_app.shifted"

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (9 * List.length expected))

let shifted_case (path, probes) =
  let name = frame_name path in
  path >:: fun _ ->
  let got = read probes in
  let none_or region =
    assert_bool
      (Printf.sprintf "expected None or Some %s, got %s" (show_region region)
         (show_read got))
      (got = None || got = Some region)
  in
  match name with
  (* Cream tutorial card can shift into Kitakami's Crystal Pool white. *)
  | "map-tutorial-page-1" -> none_or Kitakami
  (* Saved 640 px wide, so its exit button matches only at some shifts. *)
  | "at-sea-small" -> none_or Blueberry
  | _ ->
      assert_that
        (List.assoc_opt name expected)
        (is_some_and (equal_to ~printer:show_read got))

(* The same patches with no exit button on the screen are no map. *)
let no_region_off_the_map _ =
  let anchors = [ "paldea-anchor"; "kitakami-anchor"; "blueberry-open" ] in
  let after_r =
    List.filter (fun (path, _) -> List.mem (frame_name path) anchors) shifted
  in
  assert_that (List.length after_r) (equal_to ~printer:string_of_int 27);
  List.iter
    (fun (_, probes) ->
      assert_that
        (read (List.remove_assoc "sv.map_exit" probes))
        (equal_to ~printer:show_read None))
    after_r

let () =
  run_test_tt_main
    ("SV map region"
    >::: [
           "map_app theme expectations" >:: map_app_theme;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "no region without the map's exit button" >:: no_region_off_the_map;
         ]
         @ List.map shifted_case shifted)
