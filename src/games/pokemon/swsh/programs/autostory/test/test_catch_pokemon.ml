(* Unit tests for Swsh_autostory.Catch_pokemon.
   [fake_game_steps] stands in for the Switch daemon and screen readers:
   [read_screen] replays a scripted sequence of [Catch_pokemon.screen] values
   (falling back to a default screen once exhausted), and [submit] records
   pressed buttons while advancing a synthetic monotonic clock by each
   command's duration. *)

open OUnit2
open Matchers
module Catch = Swsh_autostory.Catch_pokemon
module Dialog = Swsh_readers.Dialog_box
module Fade = Swsh_readers.Fade

let long_timeout_ms = 60_000
let short_timeout_ms = 500
let default_max_balls = 5
let quiet_reads_before_action = 4

let quiet_screen : Catch.screen =
  {
    main_menu = false;
    battle_slot = None;
    dialog = Dialog.No_dialog;
    fade = Fade.None;
  }

let battle_screen slot : Catch.screen =
  { quiet_screen with battle_slot = Some slot }

let main_menu_screen : Catch.screen = { quiet_screen with main_menu = true }

let dialog_screen : Catch.screen =
  { quiet_screen with dialog = Dialog.White_dialog }

let quiet_frames n = List.init n (fun _ -> quiet_screen)

let fake_game_steps ?(fallback = quiet_screen) screens =
  let remaining = ref screens in
  let pressed = ref [] in
  let clock_ms = ref 0. in
  let read_screen () =
    match !remaining with
    | screen :: rest ->
        remaining := rest;
        screen
    | [] -> fallback
  in
  let submit cmds =
    List.iter
      (function
        | Wire.Press { buttons; hold_ms; cooldown_ms; _ } ->
            clock_ms := !clock_ms +. float_of_int (hold_ms + cooldown_ms);
            List.iter (fun b -> pressed := b :: !pressed) buttons
        | Wire.Wait { wait_ms } -> clock_ms := !clock_ms +. float_of_int wait_ms)
      cmds
  in
  let steps : Catch.game_steps =
    {
      read_screen;
      submit;
      close_menu = (fun () -> Ok ());
      now = (fun () -> !clock_ms);
      log = ignore;
    }
  in
  (steps, fun () -> List.rev !pressed)

let button_list_printer buttons =
  buttons |> List.map Wire.string_of_button |> String.concat ", "

let is_ok_unit = is_ok_and_holds (equal_to ~printer:(fun () -> "()") ())

let error_code result =
  Result.map_error (fun (cause : Engine_run.Failure.cause) -> cause.code) result

let test_static_encounter_catch _ =
  let screens =
    quiet_frames quiet_reads_before_action
    @ [ dialog_screen; battle_screen 0; quiet_screen; dialog_screen ]
    @ quiet_frames quiet_reads_before_action
    @ [ main_menu_screen; quiet_screen ]
  in
  let steps, pressed = fake_game_steps screens in
  let result =
    Catch.run steps ~max_balls:default_max_balls ~timeout_ms:long_timeout_ms
  in
  assert_that result is_ok_unit;
  assert_that (pressed ())
    (equal_to ~printer:button_list_printer
       [ Wire.A; Wire.A; Wire.X; Wire.A; Wire.A; Wire.B; Wire.X; Wire.B ])

let test_retry_multiple_balls _ =
  let screens =
    [ battle_screen 0; quiet_screen; dialog_screen ]
    @ quiet_frames quiet_reads_before_action
    @ [
        quiet_screen;
        battle_screen 0;
        quiet_screen;
        main_menu_screen;
        quiet_screen;
      ]
  in
  let steps, pressed = fake_game_steps screens in
  let result =
    Catch.run steps ~max_balls:default_max_balls ~timeout_ms:long_timeout_ms
  in
  assert_that result is_ok_unit;
  assert_that (pressed ())
    (equal_to ~printer:button_list_printer
       [
         Wire.X;
         Wire.A;
         Wire.A;
         Wire.B;
         Wire.X;
         Wire.B;
         Wire.X;
         Wire.A;
         Wire.A;
         Wire.B;
       ])

let test_out_of_balls _ =
  let screens = [ battle_screen 0; quiet_screen; battle_screen 0 ] in
  let steps, pressed = fake_game_steps screens in
  let result = Catch.run steps ~max_balls:1 ~timeout_ms:long_timeout_ms in
  assert_that (error_code result)
    (is_error_and_holds (equal_to ~printer:Fun.id "out_of_balls"));
  assert_that (pressed ())
    (equal_to ~printer:button_list_printer [ Wire.X; Wire.A; Wire.A ])

let test_ball_menu_not_open _ =
  let steps, _pressed =
    fake_game_steps ~fallback:(battle_screen 0) [ battle_screen 0 ]
  in
  let result =
    Catch.run steps ~max_balls:default_max_balls ~timeout_ms:long_timeout_ms
  in
  assert_that (error_code result)
    (is_error_and_holds (equal_to ~printer:Fun.id "ball_menu_not_open"))

let test_no_encounter _ =
  let steps, pressed = fake_game_steps [] in
  let result =
    Catch.run steps ~max_balls:default_max_balls ~timeout_ms:long_timeout_ms
  in
  assert_that (error_code result)
    (is_error_and_holds (equal_to ~printer:Fun.id "no_encounter"));
  assert_that (pressed ()) (equal_to ~printer:button_list_printer [ Wire.A ])

let test_menu_not_closed _ =
  let screens = [ battle_screen 0; quiet_screen ] in
  let steps, _pressed = fake_game_steps ~fallback:main_menu_screen screens in
  let result =
    Catch.run steps ~max_balls:default_max_balls ~timeout_ms:long_timeout_ms
  in
  assert_that (error_code result)
    (is_error_and_holds (equal_to ~printer:Fun.id "menu_not_closed"))

let test_catch_timeout _ =
  let steps, _pressed = fake_game_steps ~fallback:dialog_screen [] in
  let result =
    Catch.run steps ~max_balls:default_max_balls ~timeout_ms:short_timeout_ms
  in
  assert_that (error_code result)
    (is_error_and_holds (equal_to ~printer:Fun.id "catch_timeout"))

let test_main_menu_ignored_before_first_throw _ =
  let screens =
    [
      main_menu_screen;
      battle_screen 0;
      quiet_screen;
      main_menu_screen;
      quiet_screen;
    ]
  in
  let steps, pressed = fake_game_steps screens in
  let result =
    Catch.run steps ~max_balls:default_max_balls ~timeout_ms:long_timeout_ms
  in
  assert_that result is_ok_unit;
  assert_that (pressed ())
    (equal_to ~printer:button_list_printer [ Wire.X; Wire.A; Wire.A; Wire.B ])

let () =
  run_test_tt_main
    ("swsh_catch_pokemon"
    >::: [
           "static encounter catch" >:: test_static_encounter_catch;
           "retry multiple balls" >:: test_retry_multiple_balls;
           "out of balls" >:: test_out_of_balls;
           "ball menu not open" >:: test_ball_menu_not_open;
           "no encounter" >:: test_no_encounter;
           "menu not closed" >:: test_menu_not_closed;
           "catch timeout" >:: test_catch_timeout;
           "main menu ignored before first throw"
           >:: test_main_menu_ignored_before_first_throw;
         ])
