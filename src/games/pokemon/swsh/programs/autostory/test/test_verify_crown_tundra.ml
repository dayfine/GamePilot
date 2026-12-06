(* Unit tests for Swsh_autostory.Verify_crown_tundra.
   [fake_game_steps] stands in for the Switch daemon and screen readers:
   [read_screen] replays a scripted sequence of [Verify_crown_tundra.screen]
   values (falling back to a default screen once exhausted), and [submit]
   records pressed buttons while advancing a synthetic monotonic clock by each
   command's duration. *)

open OUnit2
open Matchers
module Verify = Swsh_autostory.Verify_crown_tundra
module Dialog = Swsh_readers.Dialog_box

let long_timeout_ms = 20_000
let short_timeout_ms = 1_500

let overworld_screen : Verify.screen =
  { dialog = Dialog.No_dialog; station_menu = false }

let dialog_screen : Verify.screen =
  { dialog = Dialog.White_dialog; station_menu = false }

let station_menu_screen : Verify.screen =
  { dialog = Dialog.No_dialog; station_menu = true }

let fake_game_steps ?(fallback = overworld_screen) screens =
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
  let steps : Verify.game_steps =
    { read_screen; submit; now = (fun () -> !clock_ms); log = ignore }
  in
  (steps, fun () -> List.rev !pressed)

let button_list_printer buttons =
  buttons |> List.map Wire.string_of_button |> String.concat ", "

let is_ok_unit = is_ok_and_holds (equal_to ~printer:(fun () -> "()") ())

let error_code result =
  Result.map_error (fun (cause : Engine_run.Failure.cause) -> cause.code) result

let test_run_verifies_and_cancels _ =
  let screens =
    [
      overworld_screen;
      dialog_screen;
      station_menu_screen;
      station_menu_screen;
      overworld_screen;
    ]
  in
  let steps, pressed = fake_game_steps screens in
  let result = Verify.run steps ~timeout_ms:long_timeout_ms in
  assert_that result is_ok_unit;
  assert_that (pressed ())
    (equal_to ~printer:button_list_printer [ Wire.A; Wire.A; Wire.B ])

let test_board_selects_crown_tundra _ =
  let screens = [ overworld_screen; dialog_screen; station_menu_screen ] in
  let steps, pressed = fake_game_steps screens in
  let result =
    Verify.board ~destination:"Crown Tundra Station" steps
      ~timeout_ms:long_timeout_ms
  in
  assert_that result is_ok_unit;
  assert_that (pressed ())
    (equal_to ~printer:button_list_printer
       [ Wire.A; Wire.A; Wire.Down; Wire.A ])

let test_board_already_at_station_menu _ =
  let steps, pressed = fake_game_steps [ station_menu_screen ] in
  let result =
    Verify.board ~destination:"Crown Tundra Station" steps
      ~timeout_ms:long_timeout_ms
  in
  assert_that result is_ok_unit;
  assert_that (pressed ())
    (equal_to ~printer:button_list_printer [ Wire.Down; Wire.A ])

let test_attendant_no_dialog _ =
  let steps, pressed = fake_game_steps [] in
  let result =
    Verify.board ~destination:"Crown Tundra Station" steps
      ~timeout_ms:long_timeout_ms
  in
  assert_that (error_code result)
    (is_error_and_holds (equal_to ~printer:Fun.id "attendant_no_dialog"));
  assert_that (pressed ()) (equal_to ~printer:button_list_printer [ Wire.A ])

let test_timeout_waiting_for_menu _ =
  let steps, _pressed = fake_game_steps ~fallback:dialog_screen [] in
  let result =
    Verify.board ~destination:"Crown Tundra Station" steps
      ~timeout_ms:short_timeout_ms
  in
  assert_that (error_code result)
    (is_error_and_holds (equal_to ~printer:Fun.id "station_menu_not_shown"))

let test_station_menu_stuck _ =
  let steps, _pressed = fake_game_steps ~fallback:station_menu_screen [] in
  let result = Verify.run steps ~timeout_ms:long_timeout_ms in
  assert_that (error_code result)
    (is_error_and_holds (equal_to ~printer:Fun.id "station_menu_stuck"))

let () =
  run_test_tt_main
    ("swsh_verify_crown_tundra"
    >::: [
           "run verifies and cancels" >:: test_run_verifies_and_cancels;
           "board selects crown tundra" >:: test_board_selects_crown_tundra;
           "board already at station menu"
           >:: test_board_already_at_station_menu;
           "attendant no dialog" >:: test_attendant_no_dialog;
           "timeout waiting for menu" >:: test_timeout_waiting_for_menu;
           "station menu stuck" >:: test_station_menu_stuck;
         ])
