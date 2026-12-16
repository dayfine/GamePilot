(* Map_screen on every Map app scene frame (scenes/map_app, probed into
   fixtures/scenes.probes.jsonl) and its 9 colour shifts
   (fixtures/map_app.shifted.probes.jsonl), plus 01.02-map-tutorial's remaining
   non-map frames (images/map-tutorial, fixtures/map-tutorial*.probes.jsonl)
   for Dialog_box, Overworld, White_a_button, Main_menu, Yes_no and Map_screen.
   For Traditional Chinese map frames (map-fixed-zh-Hant, map-rotating-zh-Hant),
   Map_screen is read with the zh-Hant rotate hint probe (sv.map_rotate.zh-Hant
   substituted for sv.map_rotate). *)

open OUnit2
open Matchers
open Sv_readers
module Scenes = Reader_test_scenes

type yes_no = Yes_no.t = On_yes | On_no | Not_shown [@@deriving show]
type dialog = Dialog_box.t = No_dialog | Printing | Finished [@@deriving show]

type map = Map_screen.t = Not_shown | Tutorial | Rotating | Fixed
[@@deriving show]

(* Everything the checkpoint's readers read on one frame. *)
type reading = {
  menu : int option;
  yes_no : yes_no;
  map : map;
  dialog : dialog;
  overworld : bool;
  white_a : bool;
}
[@@deriving show]

let blank : reading =
  {
    menu = None;
    yes_no = Yes_no.Not_shown;
    map = Map_screen.Not_shown;
    dialog = No_dialog;
    overworld = false;
    white_a = false;
  }

let reading (probes : (string * Wire.probe_result) list) =
  let m : Effects.measurements = { seq = 1; t_ms = 0.; probes } in
  {
    menu = Main_menu.cursor m;
    yes_no = Yes_no.read m;
    map = Map_screen.read m;
    dialog = Dialog_box.read m;
    overworld = Overworld.shown m;
    white_a = White_a_button.shown m;
  }

let rotate_id = "sv.map_rotate"
let zh_hant_rotate_id = "sv.map_rotate.zh-Hant"

(* Substitute the zh-Hant rotate-hint probe for zh-Hant map frames. *)
let with_zh_hant_rotate probes =
  List.filter_map
    (fun (id, r) ->
      if id = rotate_id then None
      else if id = zh_hant_rotate_id then Some (rotate_id, r)
      else Some (id, r))
    probes

let is_zh_hant name = String.ends_with ~suffix:"-zh-Hant" name

let read_map ~name probes =
  let probes = if is_zh_hant name then with_zh_hant_rotate probes else probes in
  Map_screen.read { seq = 1; t_ms = 0.; probes }

let map_app_expected : (string * map) list =
  [
    ("arena-small", Fixed);
    ("at-sea-small", Fixed);
    ("blueberry-open", Fixed);
    ("center-wing-small", Fixed);
    ("clear-destination-zh-Hant", Not_shown);
    ("far-off-menu", Not_shown);
    ("fly-menu-zh-Hant-small", Not_shown);
    ("gym-card-small", Fixed);
    ("kitakami-anchor", Fixed);
    ("kitakami-fly-prompt-mossui", Not_shown);
    ("map-fixed", Fixed);
    ("map-fixed-zh-Hant", Fixed);
    ("map-place-menu", Not_shown);
    ("map-rotating", Rotating);
    ("map-rotating-zh-Hant", Rotating);
    ("map-switch-tutorial", Tutorial);
    ("map-tutorial-page-1", Tutorial);
    ("map-tutorial-page-4", Tutorial);
    ("off-east-menu", Not_shown);
    ("off-east-small", Fixed);
    ("off-south-menu", Not_shown);
    ("off-south-small", Fixed);
    ("on-icon-small", Fixed);
    ("paldea-anchor", Fixed);
    ("short-north-menu", Not_shown);
    ("short-west-menu", Not_shown);
    ("tera-raid-small", Fixed);
    ("zoomed-out-menu-small", Not_shown);
  ]

let load_scenes () =
  match Scenes.load_scenes "fixtures/scenes.probes.jsonl" with
  | Ok frames -> frames
  | Error msg -> assert_failure msg

let map_app_theme _ =
  let frames = load_scenes () in
  let check (frame : Scenes.scene_frame) want =
    let got = read_map ~name:frame.name frame.probes in
    if got = want then Ok ()
    else
      Error
        (Printf.sprintf "expected %s, got %s" (show_map want) (show_map got))
  in
  match
    Scenes.check_theme ~theme:"map_app" ~frames ~expected:map_app_expected
      ~check
  with
  | Ok () -> ()
  | Error errs ->
      assert_failure
        (String.concat "\n" (List.map Scenes.format_theme_error errs))

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

let find_frame frames name =
  List.find_opt (fun (p, _) -> frame_name p = name) frames

let map_app_shifted = fixture "map_app.shifted"

let every_map_app_shifted _ =
  assert_that
    (List.length map_app_shifted)
    (equal_to ~printer:string_of_int (9 * List.length map_app_expected))

let is_small name = String.ends_with ~suffix:"-small" name

let map_app_shifted_case (path, probes) =
  path >:: fun _ ->
  let name = frame_name path in
  let got = read_map ~name probes in
  match List.assoc_opt name map_app_expected with
  | None -> assert_failure ("no expectation for " ^ name)
  | Some Fixed when is_small name ->
      (* 640-wide frames blur the 1080p orange Y exit button under shifts. *)
      assert_bool
        (Printf.sprintf "expected Fixed or Not_shown, got %s" (show_map got))
        (got = Fixed || got = Not_shown)
  | Some want -> assert_that got (equal_to ~printer:show_map want)

let tutorial_expected =
  [
    ("bedroom-dressed", blank);
    ("clavell-outside-printing", { blank with dialog = Printing });
    ("mom-finished", { blank with dialog = Finished });
    ("outside-finished", { blank with dialog = Finished });
    ("overworld-mailbox", { blank with overworld = true });
    ("overworld-path", { blank with overworld = true });
    ("rotom-phone-card", { blank with white_a = true });
    ("stairs-walking", blank);
    ("upstairs-walking", blank);
  ]

let tutorial_frames = fixture "map-tutorial"
let tutorial_shifted = fixture "map-tutorial.shifted"

let every_tutorial_frame_expected _ =
  assert_that
    (List.length tutorial_frames)
    (equal_to ~printer:string_of_int (List.length tutorial_expected))

let tutorial_frame_case (name, want) =
  name >:: fun _ ->
  match find_frame tutorial_frames name with
  | None -> assert_failure ("no frame " ^ name)
  | Some (_, probes) ->
      assert_that (reading probes) (equal_to ~printer:show_reading want)

let every_tutorial_frame_shifted _ =
  assert_that
    (List.length tutorial_shifted)
    (equal_to ~printer:string_of_int (9 * List.length tutorial_frames))

let tutorial_shifted_case (path, probes) =
  path >:: fun _ ->
  match find_frame tutorial_frames (frame_name path) with
  | None -> assert_failure ("no original for " ^ path)
  | Some (_, original) ->
      assert_that (reading probes)
        (equal_to ~printer:show_reading (reading original))

let overworld_accepts_yellow_ball _ =
  let ball_at ?(green = 210.) fraction : Effects.measurements =
    {
      seq = 1;
      t_ms = 0.;
      probes =
        [
          ( "sv.overworld_ball",
            Wire.Color_count
              { fraction; mean = Some { r = 250.; g = green; b = 28. } } );
        ];
    }
  in
  assert_that (Overworld.shown (ball_at 0.21)) (equal_to true);
  assert_that (Overworld.shown (ball_at 0.31)) (equal_to true);
  assert_that (Overworld.shown (ball_at 0.36)) (equal_to false);
  (* The Academy bench is within the ball's fraction but is more orange. *)
  assert_that (Overworld.shown (ball_at ~green:163. 0.21)) (equal_to false)

let () =
  run_test_tt_main
    ("SV map tutorial screens"
    >::: [
           "map_app theme expectations" >:: map_app_theme;
           "every map_app frame shifted 9 ways" >:: every_map_app_shifted;
           "every non-map tutorial frame has an expectation"
           >:: every_tutorial_frame_expected;
           "every non-map tutorial frame shifted 9 ways"
           >:: every_tutorial_frame_shifted;
           "overworld accepts the radar ball and rejects scenery"
           >:: overworld_accepts_yellow_ball;
         ]
         @ List.map map_app_shifted_case map_app_shifted
         @ List.map tutorial_frame_case tutorial_expected
         @ List.map tutorial_shifted_case tutorial_shifted)
