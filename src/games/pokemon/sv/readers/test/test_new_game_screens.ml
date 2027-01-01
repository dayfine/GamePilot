(* SV's new-game readers (Language_list, New_game_screens,
   and the name keyboard's cursor as Switch.Keyboard_typing reads it) on
   console A's frames of Violet's new game (2026-11-30, images/new-game): the
   language list highlighted on its first row (the console's Traditional
   Chinese) and on English, the look picker as it opens and lit on looks 8, 3
   and 1, the empty name keyboard, the ready screen on Ready!, the opening's
   Enrollment Application after it. HOME's tiles are test_home_tile's. Each frame reads as everything it shows, once with English's label searched and once with Traditional
   Chinese's: a label reads only on a row that is not highlighted. *)

open OUnit2
open Matchers
open Sv_readers

(* Everything the new game's readers read on one frame; the keyboard's cursor
   as (row, column). *)
type reading = {
  language_row : int option;
  label_row : int option;
  look_picker : bool;
  look : int option;
  cursor : (int * int) option;
  ready_row : int option;
}
[@@deriving show]

let blank =
  {
    language_row = None;
    label_row = None;
    look_picker = false;
    look = None;
    cursor = None;
    ready_row = None;
  }

let reading (probes : (string * Wire.probe_result) list) =
  let m : Effects.measurements = { seq = 1; t_ms = 0.; probes } in
  {
    language_row = Language_list.highlighted_row m;
    label_row = Language_list.label_row m;
    look_picker = New_game_screens.look_picker_shown m;
    look = New_game_screens.highlighted_look m;
    cursor =
      Option.map
        (fun (k : Switch.Code_keyboard.key) -> (k.row, k.col))
        (Switch.Code_keyboard.cursor m);
    ready_row = New_game_screens.ready_row m;
  }

let fixture tag =
  Image_probe_fixtures.read_image_probes
    (Printf.sprintf "fixtures/new-game.%s.probes.jsonl" tag)

let frame_name path = Filename.remove_extension (Filename.basename path)

let find_frame frames name =
  List.find_opt (fun (p, _) -> frame_name p = name) frames

let picker look = { blank with look_picker = true; look }

(* Frame, then its reading with English's label searched and with Traditional
   Chinese's. *)
let expected =
  [
    ( "language-list-on-zh-hant",
      { blank with language_row = Some 0; label_row = Some 1 },
      { blank with language_row = Some 0 } );
    ( "language-list-on-english",
      { blank with language_row = Some 1 },
      { blank with language_row = Some 1; label_row = Some 0 } );
    ("look-picker-opens-unlit", picker None, picker None);
    ("look-picker-on-8", picker (Some 8), picker (Some 8));
    ("look-picker-on-3", picker (Some 3), picker (Some 3));
    ("look-picker-on-1", picker (Some 1), picker (Some 1));
    ( "name-keyboard-empty",
      { blank with cursor = Some (0, 0) },
      { blank with cursor = Some (0, 0) } );
    ( "ready-on-ready",
      { blank with ready_row = Some 0 },
      { blank with ready_row = Some 0 } );
    ("opening-enrollment", blank, blank);
  ]

(* An Altaria's white body over the whole screen: the circles' insides are as
   white as the picker's, and so are their rings. *)
let white_is_no_picker _ =
  assert_that
    (Option.map
       (fun (_, probes) -> (reading probes).look_picker)
       (find_frame
          (Image_probe_fixtures.read_image_probes "fixtures/cross.probes.jsonl")
          "altaria-fills-the-screen"))
    (is_some_and (equal_to ~printer:string_of_bool false))

let tags = [ ("en", fst); ("zh-Hant", snd) ]

let frame_cases (tag, pick) =
  let frames = fixture tag in
  let count =
    tag ^ ": every frame has an expectation" >:: fun _ ->
    assert_that (List.length frames)
      (equal_to ~printer:string_of_int (List.length expected))
  in
  count
  :: List.map
       (fun (name, en, zh) ->
         Printf.sprintf "%s %s" tag name >:: fun _ ->
         match find_frame frames name with
         | None -> assert_failure ("no frame " ^ name)
         | Some (_, probes) ->
             assert_that (reading probes)
               (equal_to ~printer:show_reading (pick (en, zh))))
       expected

let () =
  run_test_tt_main
    ("SV new-game screens"
    >::: ("a white screen is no look picker" >:: white_is_no_picker)
         :: List.concat_map frame_cases tags)
