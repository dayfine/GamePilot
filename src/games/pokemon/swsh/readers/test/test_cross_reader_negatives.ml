(* Cross-theme negative checks for SwSh's scene readers on
   fixtures/scenes.probes.jsonl: each reader must read nothing on frames
   outside its own theme, except for documented legitimate overlaps. *)

open OUnit2
open Swsh_readers
module Scenes = Reader_test_scenes

let load_scenes () =
  match Scenes.load_scenes "fixtures/scenes.probes.jsonl" with
  | Ok frames -> frames
  | Error msg -> assert_failure msg

let scenes = load_scenes ()

let measurements (f : Scenes.scene_frame) : Effects.measurements =
  { seq = 1; t_ms = 0.; probes = f.probes }

let check ~name ~theme ?(allowlist = []) read =
  name >:: fun _ ->
  match Scenes.check_cross_theme ~theme ~frames:scenes ~allowlist ~read () with
  | Ok () -> ()
  | Error errs ->
      assert_failure
        (String.concat "\n" (List.map Scenes.format_cross_theme_error errs))

let read_bool label f frame =
  if f (measurements frame) then Some label else None

let read_save frame =
  match Save_screen.read (measurements frame) with
  | Save_screen.Not_shown -> None
  | Save_screen.Prompt -> Some "prompt"
  | Save_screen.Saving_or_done -> Some "saving_or_done"

let read_dialog frame =
  match Dialog_box.read (measurements frame) with
  | Dialog_box.No_dialog -> None
  | Dialog_box.White_dialog -> Some "white"
  | Dialog_box.Black_dialog -> Some "black"

let read_fade frame =
  match Fade.read (measurements frame) with
  | Fade.None -> None
  | Fade.Black -> Some "black"
  | Fade.White -> Some "white"

let read_new_game frame =
  let m = measurements frame in
  match
    ( New_game_screen.language_slot m,
      New_game_screen.look_slot m,
      New_game_screen.confirm_yes m )
  with
  | Some i, _, _ -> Some (Printf.sprintf "language(%d)" i)
  | _, Some i, _ -> Some (Printf.sprintf "look(%d)" i)
  | _, _, true -> Some "confirm_yes"
  | None, None, false -> None

let read_area_banner frame =
  let m = measurements frame in
  match Area_banner.area m with
  | Some a -> Some a
  | None -> if Area_banner.shown m then Some "shown" else None

let allow theme name reason : Scenes.allow_entry = { theme; name; reason }

let area_banner_overworld_frames =
  [
    "bridge-field-1";
    "bridge-field-2";
    "bridge-field-3";
    "bridge-field-4";
    "dusty-bowl-1";
    "dusty-bowl-2";
    "dusty-bowl-3";
    "motostoke-riverbank-1";
    "motostoke-riverbank-2";
    "motostoke-riverbank-3";
    "north-lake-miloch-1";
    "north-lake-miloch-2";
    "north-lake-miloch-3";
    "not-fading-out";
    "not-fading-out-dark";
    "not-riverbank-night";
    "not-sliding-in";
    "not-wild-area-grass";
    "stony-wilderness-1";
    "stony-wilderness-2";
    "stony-wilderness-3";
    "wedgehurst-1";
    "wedgehurst-2";
  ]

let y_comm_allowlist =
  List.map
    (fun name ->
      allow "area_banner" name
        "free-control overworld frame showing the Y-Comm icon in the \
         bottom-left")
    area_banner_overworld_frames

let () =
  run_test_tt_main
    ("SwSh cross-reader negatives"
    >::: [
           check ~name:"Main_menu" ~theme:"menus"
             ~allowlist:
               [
                 allow "y_comm" "not-x-menu"
                   "X menu frame used as a Y-Comm negative";
               ]
             (read_bool "shown" Main_menu.shown);
           check ~name:"Options_menu" ~theme:"menus"
             (read_bool "shown" Options_menu.shown);
           check ~name:"Save_screen" ~theme:"menus" read_save;
           check ~name:"Dialog_box" ~theme:"menus"
             ~allowlist:
               [
                 allow "y_comm" "not-mission-cleared-dialog"
                   "white dialog box frame used as a Y-Comm negative";
                 allow "y_comm" "free-white-glow"
                   "known false positive: bright white glow over the bottom \
                    band reads as a white dialog box";
               ]
             read_dialog;
           check ~name:"Fade" ~theme:"menus" read_fade;
           check ~name:"Battle_menu" ~theme:"menus"
             ~allowlist:
               [
                 allow "y_comm" "not-battle-menu"
                   "battle menu frame used as a Y-Comm negative";
               ]
             (read_bool "shown" Battle_menu.shown);
           check ~name:"Station_menu" ~theme:"menus"
             (read_bool "shown" Station_menu.shown);
           check ~name:"New_game_screen" ~theme:"menus" read_new_game;
           check ~name:"Switch.Number_keyboard" ~theme:"menus"
             (read_bool "ok_lit" Switch.Number_keyboard.ok_lit);
           check ~name:"Area_banner" ~theme:"area_banner" read_area_banner;
           check ~name:"Y_comm_icon" ~theme:"y_comm" ~allowlist:y_comm_allowlist
             (read_bool "shown" Y_comm_icon.shown);
         ])
