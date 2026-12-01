(* 01.01-options' readers (Main_menu, Options_menu, Yes_no, Dialog_box) on
   console A's frames of the checkpoint's screens (English, 2026-11-30,
   images/settings): the bedroom, the main menu on Options and on Save (and on
   Options over a dark blue background), the
   save's Yes/No, saving and saved messages, the Options list with Text Speed
   (Normal, Fast), Skip Cutscenes (Off, On) and Show Nicknames (Don't show)
   highlighted (and Text Speed on Normal in Scarlet's orange list, 2026-11-30),
   and the settings' prompts: printing, finished, on Yes, the
   two-line warning and notice before "skip cutscenes?", and "Your settings
   have been saved.". Each frame reads as everything it shows, with each of
   three rows searched for the value 01.01-options sets on it; and each frame
   with its colors shifted as another capture card might show it
   (fixtures/settings.<row>.shifted.probes.jsonl, regen_fixture.sh:
   brightness times 0.9 and 1.1, one channel plus or minus 12, 10% toward
   mid-grey), named <shift>/<frame>, reads as the frame itself. *)

open OUnit2
open Matchers
open Sv_readers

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

let fixture path = Image_probe_fixtures.read_image_probes path
let frame_name path = Filename.remove_extension (Filename.basename path)

let find_frame frames name =
  List.find_opt (fun (p, _) -> frame_name p = name) frames

(* Frame, then its reading with Text Speed searched for Fast, Skip Cutscenes
   for On and Show Nicknames for Don't show. *)
let expected =
  [
    ("bedroom", blank, blank, blank);
    ( "main-menu-dark-background",
      { blank with menu = Some 0 },
      { blank with menu = Some 0 },
      { blank with menu = Some 0 } );
    ( "main-menu-on-options",
      { blank with menu = Some 0 },
      { blank with menu = Some 0 },
      { blank with menu = Some 0 } );
    ( "main-menu-on-save",
      { blank with menu = Some 1 },
      { blank with menu = Some 1 },
      { blank with menu = Some 1 } );
    ( "options-prompt-finished",
      { blank with options = true; on_row = true; dialog = Finished },
      { blank with options = true; dialog = Finished },
      { blank with options = true; dialog = Finished } );
    ( "options-prompt-on-yes",
      {
        blank with
        options = true;
        on_row = true;
        yes_no = On_yes;
        dialog = Printing;
      },
      { blank with options = true; yes_no = On_yes; dialog = Printing },
      { blank with options = true; yes_no = On_yes; dialog = Printing } );
    ( "options-prompt-printing",
      { blank with options = true; on_row = true; dialog = Printing },
      { blank with options = true; dialog = Printing },
      { blank with options = true; dialog = Printing } );
    ( "options-settings-saved",
      {
        blank with
        options = true;
        on_row = true;
        value_set = true;
        dialog = Finished;
      },
      { blank with options = true; dialog = Finished },
      { blank with options = true; dialog = Finished } );
    ( "options-show-nicknames-dont-show",
      { blank with options = true },
      { blank with options = true },
      { blank with options = true; on_row = true; value_set = true } );
    ( "options-skip-cutscenes-off",
      { blank with options = true },
      { blank with options = true; on_row = true },
      { blank with options = true } );
    ( "options-skip-cutscenes-on",
      { blank with options = true },
      { blank with options = true; on_row = true; value_set = true },
      { blank with options = true } );
    ( "options-skip-cutscenes-sure-on-yes",
      {
        blank with
        options = true;
        on_row = true;
        value_set = true;
        yes_no = On_yes;
        dialog = Printing;
      },
      { blank with options = true; yes_no = On_yes; dialog = Printing },
      { blank with options = true; yes_no = On_yes; dialog = Printing } );
    ( "options-skip-warning-two-lines",
      {
        blank with
        options = true;
        on_row = true;
        value_set = true;
        dialog = Finished;
      },
      { blank with options = true; dialog = Finished },
      { blank with options = true; dialog = Finished } );
    ( "options-text-speed-fast",
      { blank with options = true; on_row = true; value_set = true },
      { blank with options = true },
      { blank with options = true } );
    ( "options-text-speed-normal",
      { blank with options = true; on_row = true },
      { blank with options = true },
      { blank with options = true } );
    ( "options-scarlet-text-speed-normal",
      { blank with options = true; on_row = true },
      { blank with options = true },
      { blank with options = true } );
    ( "options-warning-two-lines",
      {
        blank with
        options = true;
        on_row = true;
        value_set = true;
        dialog = Finished;
      },
      { blank with options = true; dialog = Finished },
      { blank with options = true; dialog = Finished } );
    ( "save-prompt-on-yes",
      { blank with menu = Some 1; yes_no = On_yes; dialog = Printing },
      { blank with menu = Some 1; yes_no = On_yes; dialog = Printing },
      { blank with menu = Some 1; yes_no = On_yes; dialog = Printing } );
    ( "saved-message",
      { blank with menu = Some 1; dialog = Finished },
      { blank with menu = Some 1; dialog = Finished },
      { blank with menu = Some 1; dialog = Finished } );
    ( "saving",
      { blank with menu = Some 1; dialog = Printing },
      { blank with menu = Some 1; dialog = Printing },
      { blank with menu = Some 1; dialog = Printing } );
  ]

let rows = [ "text-speed"; "skip-cutscenes"; "show-nicknames" ]

let pick row (_, t, s, n) =
  match row with "text-speed" -> t | "skip-cutscenes" -> s | _ -> n

let frame_cases row =
  let frames =
    fixture (Printf.sprintf "fixtures/settings.%s.probes.jsonl" row)
  in
  let count =
    row ^ ": every frame has an expectation" >:: fun _ ->
    assert_that (List.length frames)
      (equal_to ~printer:string_of_int (List.length expected))
  in
  count
  :: List.map
       (fun ((name, _, _, _) as e) ->
         Printf.sprintf "%s %s" row name >:: fun _ ->
         match find_frame frames name with
         | None -> assert_failure ("no frame " ^ name)
         | Some (_, probes) ->
             assert_that (reading probes)
               (equal_to ~printer:show_reading (pick row e)))
       expected

let shifted_cases row =
  let originals =
    fixture (Printf.sprintf "fixtures/settings.%s.probes.jsonl" row)
  in
  let shifted =
    fixture (Printf.sprintf "fixtures/settings.%s.shifted.probes.jsonl" row)
  in
  let count =
    row ^ ": every frame shifted 9 ways" >:: fun _ ->
    assert_that (List.length shifted)
      (equal_to ~printer:string_of_int (9 * List.length originals))
  in
  count
  :: List.map
       (fun (path, probes) ->
         Printf.sprintf "%s %s" row path >:: fun _ ->
         match find_frame originals (frame_name path) with
         | None -> assert_failure ("no original for " ^ path)
         | Some (_, original) ->
             assert_that (reading probes)
               (equal_to ~printer:show_reading (reading original)))
       shifted

let () =
  run_test_tt_main
    ("SV settings screens"
    >::: List.concat_map frame_cases rows @ List.concat_map shifted_cases rows)
