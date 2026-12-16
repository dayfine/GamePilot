(* 01.01-options' readers (Main_menu, Options_menu, Yes_no, Dialog_box) on
   every Options scene frame (scenes/options, probed into
   fixtures/scenes.probes.jsonl) and its 9 colour shifts
   (fixtures/options.shifted.probes.jsonl), plus 01.01-options' remaining
   non-Options frames (images/settings, fixtures/settings*.probes.jsonl: the
   bedroom, main menu and save prompts). English frames are checked with each
   of the three rows 01.01-options sets (Text Speed = Fast, Skip Cutscenes = On,
   Show Nicknames = Don't show); Traditional Chinese frames (-zh-Hant) are
   checked with every row 01.01-options sets, and their row-template headroom
   is printed. *)

open OUnit2
open Matchers
open Sv_readers
module Scenes = Reader_test_scenes

type yes_no = Yes_no.t = On_yes | On_no | Not_shown [@@deriving show]
type dialog = Dialog_box.t = No_dialog | Printing | Finished [@@deriving show]

(* Everything the checkpoint's readers read on one frame. *)
type reading = {
  menu : int option;
  options : bool;
  on_row : bool;
  value_set : bool;
  yes_no : yes_no;
  dialog : dialog;
}
[@@deriving show]

let blank =
  {
    menu = None;
    options = false;
    on_row = false;
    value_set = false;
    yes_no = Not_shown;
    dialog = No_dialog;
  }

let reading (probes : (string * Wire.probe_result) list) =
  let m : Effects.measurements = { seq = 1; t_ms = 0.; probes } in
  {
    menu = Main_menu.cursor m;
    options = Options_menu.shown m;
    on_row = Options_menu.on_row m;
    value_set = Options_menu.value_set m;
    yes_no = Yes_no.read m;
    dialog = Dialog_box.read m;
  }

let with_target ~language ~row ~value probes =
  let row_key = Printf.sprintf "sv.options_row.%s.%s" language row in
  let value_key = Printf.sprintf "sv.options_value.%s.%s" language value in
  let extra =
    List.filter_map
      (fun (id, r) ->
        if id = row_key then Some ("sv.options_row", r)
        else if id = value_key then Some ("sv.options_value", r)
        else None)
      probes
  in
  extra @ probes

let en_sets =
  [
    ("text-speed", "fast");
    ("skip-cutscenes", "on");
    ("show-nicknames", "dont-show");
  ]

let zh_hant_sets =
  [
    ("text-speed", "fast");
    ("skip-move-learning", "on");
    ("send-to-boxes", "automatic");
    ("give-nicknames", "off");
    ("vertical-camera-controls", "regular");
    ("horizontal-camera-controls", "regular");
    ("camera-support", "off");
    ("camera-interpolation", "normal");
    ("camera-distance", "close");
    ("autosave", "off");
    ("show-nicknames", "dont-show");
    ("skip-cutscenes", "on");
    ("controller-rumble", "on");
    ("helping-functions", "off");
  ]

type options_expectation = English of reading * reading * reading | Zh_hant

let en_options_expected : (string * options_expectation) list =
  [
    ( "options-prompt-finished",
      English
        ( { blank with options = true; on_row = true; dialog = Finished },
          { blank with options = true; dialog = Finished },
          { blank with options = true; dialog = Finished } ) );
    ( "options-prompt-on-yes",
      English
        ( {
            blank with
            options = true;
            on_row = true;
            yes_no = On_yes;
            dialog = Printing;
          },
          { blank with options = true; yes_no = On_yes; dialog = Printing },
          { blank with options = true; yes_no = On_yes; dialog = Printing } ) );
    ( "options-prompt-printing",
      English
        ( { blank with options = true; on_row = true; dialog = Printing },
          { blank with options = true; dialog = Printing },
          { blank with options = true; dialog = Printing } ) );
    ( "options-scarlet-text-speed-normal",
      English
        ( { blank with options = true; on_row = true },
          { blank with options = true },
          { blank with options = true } ) );
    ( "options-settings-saved",
      English
        ( {
            blank with
            options = true;
            on_row = true;
            value_set = true;
            dialog = Finished;
          },
          { blank with options = true; dialog = Finished },
          { blank with options = true; dialog = Finished } ) );
    ( "options-show-nicknames-dont-show",
      English
        ( { blank with options = true },
          { blank with options = true },
          { blank with options = true; on_row = true; value_set = true } ) );
    ( "options-skip-cutscenes-off",
      English
        ( { blank with options = true },
          { blank with options = true; on_row = true },
          { blank with options = true } ) );
    ( "options-skip-cutscenes-on",
      English
        ( { blank with options = true },
          { blank with options = true; on_row = true; value_set = true },
          { blank with options = true } ) );
    ( "options-skip-cutscenes-sure-on-yes",
      English
        ( {
            blank with
            options = true;
            on_row = true;
            value_set = true;
            yes_no = On_yes;
            dialog = Printing;
          },
          { blank with options = true; yes_no = On_yes; dialog = Printing },
          { blank with options = true; yes_no = On_yes; dialog = Printing } ) );
    ( "options-skip-warning-two-lines",
      English
        ( {
            blank with
            options = true;
            on_row = true;
            value_set = true;
            dialog = Finished;
          },
          { blank with options = true; dialog = Finished },
          { blank with options = true; dialog = Finished } ) );
    ( "options-text-speed-fast",
      English
        ( { blank with options = true; on_row = true; value_set = true },
          { blank with options = true },
          { blank with options = true } ) );
    ( "options-text-speed-normal",
      English
        ( { blank with options = true; on_row = true },
          { blank with options = true },
          { blank with options = true } ) );
    ( "options-warning-two-lines",
      English
        ( {
            blank with
            options = true;
            on_row = true;
            value_set = true;
            dialog = Finished;
          },
          { blank with options = true; dialog = Finished },
          { blank with options = true; dialog = Finished } ) );
  ]

let zh_hant_frames =
  [
    "autosave-on-zh-Hant";
    "background-music-volume-zh-Hant";
    "camera-distance-close-zh-Hant";
    "camera-interpolation-normal-zh-Hant";
    "camera-support-on-zh-Hant";
    "controller-rumble-on-zh-Hant";
    "give-nicknames-on-zh-Hant";
    "helping-functions-on-zh-Hant";
    "horizontal-camera-controls-regular-zh-Hant";
    "pokemon-cries-volume-zh-Hant";
    "send-to-boxes-automatic-zh-Hant";
    "send-to-boxes-manual-zh-Hant";
    "show-nicknames-dont-show-zh-Hant";
    "show-nicknames-show-zh-Hant";
    "skip-cutscenes-off-zh-Hant";
    "skip-move-learning-off-zh-Hant";
    "sound-effects-volume-zh-Hant";
    "text-speed-fast-zh-Hant";
    "text-speed-normal-zh-Hant";
    "vertical-camera-controls-regular-zh-Hant";
  ]

let options_expected =
  en_options_expected @ List.map (fun name -> (name, Zh_hant)) zh_hant_frames

let zh_hant_suffix = "-zh-Hant"

let strip_zh_hant name =
  let len = String.length name - String.length zh_hant_suffix in
  String.sub name 0 len

let check_pairs ~language probes pairs =
  let rec loop = function
    | [] -> Ok ()
    | (row, value, want) :: rest ->
        let got = reading (with_target ~language ~row ~value probes) in
        if got = want then loop rest
        else
          Error
            (Printf.sprintf "%s %s: expected %s, got %s" language row
               (show_reading want) (show_reading got))
  in
  loop pairs

let check_options_frame ~name probes = function
  | English (t, s, n) ->
      let wants = [ t; s; n ] in
      let pairs = List.map2 (fun (r, v) w -> (r, v, w)) en_sets wants in
      check_pairs ~language:"en" probes pairs
  | Zh_hant ->
      let stem = strip_zh_hant name in
      let pairs =
        List.map
          (fun (row, value) ->
            let on_row = String.starts_with ~prefix:(row ^ "-") stem in
            let value_set = on_row && stem = row ^ "-" ^ value in
            (row, value, { blank with options = true; on_row; value_set }))
          zh_hant_sets
      in
      check_pairs ~language:"zh-Hant" probes pairs

let load_scenes () =
  match Scenes.load_scenes "fixtures/scenes.probes.jsonl" with
  | Ok frames -> frames
  | Error msg -> assert_failure msg

let options_theme _ =
  let frames = load_scenes () in
  let check (frame : Scenes.scene_frame) want =
    check_options_frame ~name:frame.name frame.probes want
  in
  match
    Scenes.check_theme ~theme:"options" ~frames ~expected:options_expected
      ~check
  with
  | Ok () -> ()
  | Error errs ->
      assert_failure
        (String.concat "\n" (List.map Scenes.format_theme_error errs))

let row_score row probes =
  let key = "sv.options_row.zh-Hant." ^ row in
  match List.assoc_opt key probes with
  | Some (Wire.Template_match { score; _ }) -> score
  | _ -> Float.infinity

let zh_hant_headroom_case (row, _) =
  "zh-Hant " ^ row ^ ": headroom" >:: fun _ ->
  let frames =
    (Scenes.theme_frames ~theme:"options" (load_scenes ())).in_theme
    |> List.filter (fun (f : Scenes.scene_frame) ->
           String.ends_with ~suffix:zh_hant_suffix f.name)
  in
  let own (f : Scenes.scene_frame) =
    String.starts_with ~prefix:(row ^ "-") (strip_zh_hant f.name)
  in
  let scores own_frame =
    List.filter_map
      (fun (f : Scenes.scene_frame) ->
        if own f = own_frame then Some (row_score row f.probes) else None)
      frames
  in
  let mine = List.fold_left Float.max 0. (scores true)
  and others = List.fold_left Float.min Float.infinity (scores false) in
  Printf.printf "zh-Hant %s: own %.3f, others %.3f (max %.2f)\n" row mine others
    Options_menu.max_score;
  assert_bool "row reads on its own frames" (mine <= Options_menu.max_score);
  assert_bool "row reads nowhere else" (others > Options_menu.max_score)

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

let find_frame frames name =
  List.find_opt (fun (p, _) -> frame_name p = name) frames

let options_shifted = fixture "options.shifted"

let every_options_shifted _ =
  assert_that
    (List.length options_shifted)
    (equal_to ~printer:string_of_int (9 * List.length options_expected))

let options_shifted_case (path, probes) =
  path >:: fun _ ->
  let name = frame_name path in
  match List.assoc_opt name options_expected with
  | None -> assert_failure ("no expectation for " ^ name)
  | Some want -> (
      match check_options_frame ~name probes want with
      | Ok () -> ()
      | Error msg -> assert_failure msg)

let settings_expected =
  [
    ("bedroom", blank);
    ("main-menu-dark-background", { blank with menu = Some 0 });
    ("main-menu-on-options", { blank with menu = Some 0 });
    ("main-menu-on-save", { blank with menu = Some 1 });
    ( "save-prompt-on-yes",
      { blank with menu = Some 1; yes_no = On_yes; dialog = Printing } );
    ("saved-message", { blank with menu = Some 1; dialog = Finished });
    ("saving", { blank with menu = Some 1; dialog = Printing });
  ]

let settings_frames = fixture "settings"
let settings_shifted = fixture "settings.shifted"

let every_settings_frame_expected _ =
  assert_that
    (List.length settings_frames)
    (equal_to ~printer:string_of_int (List.length settings_expected))

let settings_frame_case (name, want) =
  name >:: fun _ ->
  match find_frame settings_frames name with
  | None -> assert_failure ("no frame " ^ name)
  | Some (_, probes) ->
      assert_that (reading probes) (equal_to ~printer:show_reading want)

let every_settings_frame_shifted _ =
  assert_that
    (List.length settings_shifted)
    (equal_to ~printer:string_of_int (9 * List.length settings_frames))

let settings_shifted_case (path, probes) =
  path >:: fun _ ->
  match find_frame settings_frames (frame_name path) with
  | None -> assert_failure ("no original for " ^ path)
  | Some (_, original) ->
      assert_that (reading probes)
        (equal_to ~printer:show_reading (reading original))

let () =
  run_test_tt_main
    ("SV settings screens"
    >::: [
           "options theme expectations" >:: options_theme;
           "every options frame shifted 9 ways" >:: every_options_shifted;
           "every non-options settings frame has an expectation"
           >:: every_settings_frame_expected;
           "every non-options settings frame shifted 9 ways"
           >:: every_settings_frame_shifted;
         ]
         @ List.map zh_hant_headroom_case zh_hant_sets
         @ List.map options_shifted_case options_shifted
         @ List.map settings_frame_case settings_expected
         @ List.map settings_shifted_case settings_shifted)
