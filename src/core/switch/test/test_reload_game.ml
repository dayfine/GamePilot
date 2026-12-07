(* Reload_game: closing the running game, starting a HOME tile, waiting for
   boot, pressing A at the title screen, and waiting for the save to load in
   one session, on a scripted console B (Scripted_home). *)

open OUnit2
open Matchers
open Switch
module S = Scripted_home

type timings = Reload_game.timings = { boot_wait_ms : int; title_wait_ms : int }
[@@deriving test_matcher, show]

type outcome = (unit, string) result [@@deriving show]

let is_outcome = equal_to ~printer:show_outcome
let is_screen = equal_to ~printer:S.screen_name

(* A Switch console that transitions through HOME -> close -> start -> boot
   (Black -> Intro) -> A on Intro -> Game. *)
let console () =
  let running = ref true in
  fun t b screen ->
    let show after s = S.show t ~after s in
    match (b, screen) with
    | Wire.Home, S.Game -> show 300 S.Home_fire_red_last
    | Wire.X, S.Home_fire_red_last when !running -> show 300 S.Close_popup
    | Wire.A, S.Close_popup ->
        running := false;
        show 1000 S.Home_bdsp_last
    | Wire.Right, S.Home_bdsp_last -> show 200 S.Home_on_fire_red
    | Wire.A, S.Home_on_fire_red -> show 800 S.User_select
    | Wire.A, S.User_select ->
        show 300 S.Black;
        show 600 S.Intro
    | Wire.A, S.Intro -> show 200 S.Game
    | _ -> ()

(* A user select A never gets past. *)
let user_select_stays t b screen =
  let show after s = S.show t ~after s in
  match (b, screen) with
  | Wire.X, S.Home_fire_red_last -> show 300 S.Close_popup
  | Wire.A, S.Close_popup -> show 1000 S.Home_bdsp_last
  | Wire.Right, S.Home_bdsp_last -> show 200 S.Home_on_fire_red
  | Wire.A, (S.Home_on_fire_red | S.User_select) -> show 300 S.User_select
  | _ -> ()

(* A launch whose black falls back to HOME: the game never shows. *)
let launch_back_to_home t b screen =
  let show after s = S.show t ~after s in
  match (b, screen) with
  | Wire.X, S.Home_fire_red_last -> show 300 S.Close_popup
  | Wire.A, S.Close_popup -> show 1000 S.Home_bdsp_last
  | Wire.Right, S.Home_bdsp_last -> show 200 S.Home_on_fire_red
  | Wire.A, S.Home_on_fire_red -> show 800 S.User_select
  | Wire.A, S.User_select ->
      show 300 S.Black;
      show 600 S.Home_bdsp_last
  | _ -> ()

let picture = Fire_red.nso_gba_picture

let test_default_timings _ =
  assert_that Reload_game.default_timings
    (match_timings
       ~boot_wait_ms:(equal_to ~printer:string_of_int 25_000)
       ~title_wait_ms:(equal_to ~printer:string_of_int 22_000))

let test_reload_from_home _ =
  let t = S.create ~start:S.Home_fire_red_last (console ()) in
  let timings = { boot_wait_ms = 500; title_wait_ms = 400 } in
  let result =
    S.run t (fun () ->
        Reload_game.run ~log:ignore ~picture ~game_slot:2 ~timings ())
  in
  assert_that result (is_outcome (Ok ()));
  assert_that (S.screen_at t t.clock_ms) (is_screen S.Game);
  (* Last press sent is the title-screen A. *)
  assert_that (List.hd t.presses) (equal_to ~printer:Fun.id "A")

let test_reload_from_in_game _ =
  let t = S.create ~start:S.Game (console ()) in
  let timings = { boot_wait_ms = 500; title_wait_ms = 400 } in
  let result =
    S.run t (fun () ->
        Reload_game.run ~log:ignore ~picture ~game_slot:2 ~timings ())
  in
  assert_that result (is_outcome (Ok ()));
  assert_that (S.screen_at t t.clock_ms) (is_screen S.Game)

let test_zero_waits_skip_waiting _ =
  let t_wait = S.create ~start:S.Home_fire_red_last (console ()) in
  let t_zero = S.create ~start:S.Home_fire_red_last (console ()) in
  let r_wait =
    S.run t_wait (fun () ->
        Reload_game.run ~log:ignore ~picture ~game_slot:2
          ~timings:{ boot_wait_ms = 500; title_wait_ms = 400 }
          ())
  in
  let r_zero =
    S.run t_zero (fun () ->
        Reload_game.run ~log:ignore ~picture ~game_slot:2
          ~timings:{ boot_wait_ms = 0; title_wait_ms = 0 }
          ())
  in
  assert_that r_wait (is_outcome (Ok ()));
  assert_that r_zero (is_outcome (Ok ()));
  assert_that
    (t_wait.clock_ms - t_zero.clock_ms)
    (equal_to ~printer:string_of_int 900)

let test_close_failure_stops_early _ =
  let t = S.create ~start:S.Game (fun _ _ _ -> ()) in
  let result =
    S.run t (fun () ->
        Reload_game.run ~log:ignore ~picture ~game_slot:1
          ~timings:{ boot_wait_ms = 500; title_wait_ms = 400 }
          ())
  in
  assert_that result (is_outcome (Error "Unable to find Switch Home"));
  assert_that (S.screen_at t t.clock_ms) (is_screen S.Game)

let test_start_failure_stops_before_title_a _ =
  let t = S.create ~start:S.Home_fire_red_last user_select_stays in
  let result =
    S.run t (fun () ->
        Reload_game.run ~log:ignore ~picture ~game_slot:2
          ~timings:{ boot_wait_ms = 500; title_wait_ms = 400 }
          ())
  in
  assert_that result (is_outcome (Error "Failed to start game."));
  assert_that (S.screen_at t t.clock_ms) (is_screen S.User_select)

let test_still_on_home_is_an_error _ =
  let t = S.create ~start:S.Home_fire_red_last launch_back_to_home in
  let result =
    S.run t (fun () ->
        Reload_game.run ~log:ignore ~picture ~game_slot:2
          ~timings:{ boot_wait_ms = 500; title_wait_ms = 400 }
          ())
  in
  assert_that result
    (is_outcome
       (Error
          ("still on "
          ^ Home_screen.to_string (Home { cursor = Some 0; game_tile = Some 1 })
          ^ " after the reload's waits")))

let () =
  run_test_tt_main
    ("reload_game"
    >::: [
           "default timings" >:: test_default_timings;
           "reload from HOME" >:: test_reload_from_home;
           "reload from in-game" >:: test_reload_from_in_game;
           "zero waits skip waiting" >:: test_zero_waits_skip_waiting;
           "close failure stops early" >:: test_close_failure_stops_early;
           "start failure stops before title A"
           >:: test_start_failure_stops_before_title_a;
           "still on HOME is an error" >:: test_still_on_home_is_an_error;
         ])
