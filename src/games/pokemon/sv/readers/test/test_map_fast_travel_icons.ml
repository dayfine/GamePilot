(* Map_fast_travel_icons on every Map app scene frame (scenes/map_app, probed
   into fixtures/scenes.probes.jsonl) and its 9 colour shifts
   (fixtures/map_app.shifted.probes.jsonl): each frame's icons are listed —
   those every read must find, and those a blurred 640-wide frame may lose; the
   read keeps only icons away from the Centers it reads. Shifted as another
   capture card might show them, the 1080p frames read the same; the 640-wide
   ones may lose an icon but read nothing else. *)

open OUnit2
open Matchers
open Sv_readers
module Scenes = Reader_test_scenes

type icon = Map_fast_travel_icons.icon = { x : float; y : float }

let read (probes : (string * Wire.probe_result) list) =
  Map_fast_travel_icons.read_away_from_centres { seq = 1; t_ms = 0.; probes }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

type icons = { must : (float * float) list; may : (float * float) list }

let none = { must = []; may = [] }

let expected : (string * icons) list =
  [
    ("arena-small", { must = []; may = [ (656., 720.) ] });
    ("at-sea-small", none);
    ("blueberry-open", none);
    ("center-wing-small", none);
    ("clear-destination-zh-Hant", none);
    ("far-off-menu", none);
    ("fly-menu-zh-Hant-small", none);
    ("gym-card-small", none);
    ("kitakami-anchor", none);
    ("kitakami-fly-prompt-mossui", none);
    ("map-fixed", none);
    ("map-fixed-zh-Hant", { must = [ (790., 519.) ]; may = [] });
    ("map-place-menu", none);
    ("map-rotating", none);
    ("map-rotating-zh-Hant", { must = [ (952., 369.) ]; may = [] });
    ("map-switch-tutorial", none);
    ("map-tutorial-page-1", none);
    ("map-tutorial-page-4", { must = [ (1184., 356.) ]; may = [] });
    ("off-east-menu", { must = [ (722., 253.) ]; may = [] });
    ("off-east-small", none);
    ("off-south-menu", { must = [ (692., 493.) ]; may = [] });
    ("off-south-small", none);
    ("on-icon-small", { must = []; may = [ (596., 603.) ] });
    ("paldea-anchor", none);
    ("short-north-menu", { must = [ (924., 601.) ]; may = [] });
    ("short-west-menu", { must = [ (894., 571.) ]; may = [] });
    ("tera-raid-small", none);
    ("zoomed-out-menu-small", none);
  ]

let is_small name = String.ends_with ~suffix:"-small" name

(* A read centre this close to a listed one is that icon. *)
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
          Some
            (Printf.sprintf "an icon at (%.0f, %.0f) is no fast-travel icon" i.x
               i.y))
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

(* Without the Centers, the badge by Levincia's Center reads as an icon: what
   away_from_centres is for. *)
let badge_without_centres _ =
  let frames = load_scenes () in
  let frame =
    List.find
      (fun (f : Scenes.scene_frame) -> f.name = "short-west-menu")
      frames
  in
  let all =
    Map_fast_travel_icons.read { seq = 1; t_ms = 0.; probes = frame.probes }
  in
  assert_bool
    (Printf.sprintf "no badge read: %s" (show_icons all))
    (List.exists (near (1350., 824.)) all)

let () =
  run_test_tt_main
    ("SV map fast-travel icons"
    >::: [
           "map_app theme expectations" >:: map_app_theme;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "a Center's badge reads without the Centers"
           >:: badge_without_centres;
         ]
         @ List.map shifted_case shifted)
