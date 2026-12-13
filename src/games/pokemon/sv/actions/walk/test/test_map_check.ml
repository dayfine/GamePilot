(* Map_check.read: Y opens the map, read at once (no watch for a tutorial page
   that does not show), a tutorial page that reads is turned, a rotating view is clicked fixed, ZR, the
   window read up to three times, stopping at the first read that reaches
   Map_position.min_score or is a low read near the hint (or a fair one
   inside the searched window), or at a read that
   repeats the one before (then one wide read that stands only over the bar), then B back to the overworld; the map is closed whatever the read. A map
   that never opens fails as map_failed, one that stays rotating as
   map_failed after closing, and reads all under the threshold as
   map_position_not_read. *)

open OUnit2
open Matchers
module MC = Sv_walk.Map_check
module OM = Sv_walk.Overworld_menu
module Position = Sv_readers.Minimap_position

type stage = Overworld | Map | Battle

(* A fake game: Y opens the map (unless [opens] is false) in [view]; the right
   stick's click turns a rotating view fixed unless [stuck]; A turns the
   tutorial's one page; B closes the map. From the [battle_after_presses]th
   press on (from the start when 0), a wild battle shows: no overworld, no
   map, and presses change nothing.
   Each read of the window returns the next of [scores] at (100, 200). *)
let fake_game ?(opens = true) ?(view = Sv_readers.Map_screen.Fixed)
    ?(stuck = false) ?(battle_after_presses = -1) ~scores () =
  let clock = ref 0. and pressed = ref [] and stage = ref Overworld in
  if battle_after_presses = 0 then stage := Battle;
  let shown = ref view and left = ref scores in
  let press button =
    pressed := button :: !pressed;
    match button with
    | _ when List.length !pressed = battle_after_presses -> stage := Battle
    | _ when !stage = Battle -> ()
    | Wire.Y when opens -> stage := Map
    | Wire.RStick when not stuck -> shown := Fixed
    | Wire.A when !shown = Tutorial -> shown := Fixed
    | Wire.B -> stage := Overworld
    | _ -> ()
  in
  let submit =
    List.iter (function
      | Wire.Wait { wait_ms } -> clock := !clock +. float_of_int wait_ms
      | Wire.Press { buttons; hold_ms; cooldown_ms; _ } ->
          List.iter press buttons;
          clock := !clock +. float_of_int (hold_ms + cooldown_ms))
  in
  let read_screen () : OM.screen =
    {
      overworld = !stage = Overworld;
      menu_open = false;
      map = (if !stage = Map then !shown else Not_shown);
      map_region = None;
      place_menu = No_menu;
      dialog = No_dialog;
    }
  in
  let read_position ~around:_ : Position.match_result option =
    match !left with
    | [] -> None
    | score :: rest ->
        left := rest;
        Some { point = { x = 100.; y = 200. }; score }
  in
  let menu : OM.game_steps =
    {
      read_screen;
      read_pokecenter_icons = (fun () -> []);
      read_fast_travel_icons = (fun () -> []);
      submit;
      now = (fun () -> !clock);
      failed = (fun code detail -> Engine_run.Failure.cause code detail);
      log = ignore;
    }
  in
  ( { MC.menu; read_position; read_battle_menu = (fun () -> !stage = Battle) },
    (fun () -> List.rev !pressed),
    stage )

let around : Position.point * float = ({ x = 90.; y = 210. }, 150.)

let read steps =
  MC.read steps ~around
  |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)

let buttons bs = String.concat " " (List.map Wire.string_of_button bs)

let test_reads_and_closes _ =
  let steps, pressed, stage = fake_game ~scores:[ 0.94 ] () in
  assert_that (read steps)
    (is_ok_and_holds (equal_to Position.{ x = 100.; y = 200. }));
  assert_that (pressed ()) (equal_to ~printer:buttons [ Wire.Y; ZR; ZR; B ]);
  assert_bool "back in the overworld" (!stage = Overworld)

let test_rotating_view_clicked_fixed _ =
  let steps, pressed, _ = fake_game ~view:Rotating ~scores:[ 0.94 ] () in
  assert_that (read steps) is_ok;
  assert_that (pressed ())
    (equal_to ~printer:buttons [ Wire.Y; RStick; ZR; ZR; B ])

let test_tutorial_page_turned _ =
  let steps, pressed, _ = fake_game ~view:Tutorial ~scores:[ 0.94 ] () in
  assert_that (read steps) is_ok;
  assert_that (pressed ()) (equal_to ~printer:buttons [ Wire.Y; A; ZR; ZR; B ])

(* When ZR is first pressed, on the fake clock. *)
let zr_at (steps : MC.game_steps) =
  let at = ref None in
  let has_zr = function
    | Wire.Press { buttons; _ } -> List.mem Wire.ZR buttons
    | Wire.Wait _ -> false
  in
  let submit commands =
    if List.exists has_zr commands && Option.is_none !at then
      at := Some (steps.menu.now ());
    steps.menu.submit commands
  in
  ({ steps with menu = { steps.menu with submit } }, at)

(* A map that opens with no tutorial is zoomed (ZR) right after Y's 1 s wait,
   with no watch for a tutorial first. *)
let test_no_tutorial_watch_on_a_plain_map _ =
  let steps, _, _ = fake_game ~scores:[ 0.94 ] () in
  let steps, at = zr_at steps in
  assert_that (read steps) is_ok;
  assert_that !at (equal_to (Some 1000.))

let test_weak_reads_read_again _ =
  let steps, _, _ = fake_game ~scores:[ 0.4; 0.5; 0.8 ] () in
  assert_that (read steps) is_ok

let test_no_read_fails_after_closing _ =
  let steps, _, stage = fake_game ~scores:[ 0.3; 0.35; 0.38; 0.6; 0.9 ] () in
  assert_that (read steps)
    (is_error_and_holds (equal_to "map_position_not_read"));
  assert_bool "back in the overworld" (!stage = Overworld)

(* 15.02 testing-16: the player stopped 150 px from the hint; the near reads
   fail and one wide read over the reader's bar stands. *)
let test_wide_read_over_the_bar_stands _ =
  let steps, _, stage = fake_game ~scores:[ 0.3; 0.35; 0.38; 0.9 ] () in
  assert_that (read steps)
    (is_ok_and_holds (equal_to Position.{ x = 100.; y = 200. }));
  assert_bool "back in the overworld" (!stage = Overworld)

(* 09.09 runs 3 and 4: the right place at 0.50 near the dead-reckoned end. *)
let test_low_read_near_the_hint_stands _ =
  let steps, _, stage = fake_game ~scores:[ 0.5; 0.5; 0.5 ] () in
  assert_that (read steps)
    (is_ok_and_holds (equal_to Position.{ x = 100.; y = 200. }));
  assert_bool "back in the overworld" (!stage = Overworld)

(* 09.09 run 8: the ramp top read 0.445 at the right place, nine times. *)
let test_band_edge_read_near_the_hint_stands _ =
  let steps, _, _ = fake_game ~scores:[ 0.445; 0.445; 0.445 ] () in
  assert_that (read steps)
    (is_ok_and_holds (equal_to Position.{ x = 100.; y = 200. }))

let test_low_read_far_from_the_hint_fails _ =
  let steps, _, _ = fake_game ~scores:[ 0.42; 0.42; 0.42 ] () in
  assert_that
    (MC.read steps ~around:({ x = 140.; y = 200. }, 150.)
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code))
    (is_error_and_holds (equal_to "map_position_not_read"))

(* 12.02 (Violet): an aim's ride a rock stopped short read 0.88 where it
   stood, 60 px from the middle of its leg; a read of 0.45 or more stands
   anywhere in the searched window, never outside it. *)
let test_window_read_far_from_the_hint_stands _ =
  let steps, _, _ = fake_game ~scores:[ 0.6; 0.6; 0.6 ] () in
  assert_that
    (MC.read steps ~around:({ x = 160.; y = 200. }, 80.)
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code))
    (is_ok_and_holds (equal_to Position.{ x = 100.; y = 200. }))

(* A cave's plain map reads the right place under 0.55. *)
let test_window_read_at_the_least_score_stands _ =
  let steps, _, _ = fake_game ~scores:[ 0.45; 0.45; 0.45 ] () in
  assert_that
    (MC.read steps ~around:({ x = 160.; y = 200. }, 80.)
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code))
    (is_ok_and_holds (equal_to Position.{ x = 100.; y = 200. }))

let test_window_read_outside_the_window_fails _ =
  let steps, _, _ = fake_game ~scores:[ 0.6; 0.6; 0.6 ] () in
  assert_that
    (MC.read steps ~around:({ x = 160.; y = 200. }, 50.)
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code))
    (is_error_and_holds (equal_to "map_position_not_read"))

(* Counts the reads of the map window. *)
let counted (steps : MC.game_steps) =
  let n = ref 0 in
  let read_position ~around =
    incr n;
    steps.read_position ~around
  in
  ({ steps with read_position }, n)

let test_good_read_ends_the_reads _ =
  let steps, _, _ = fake_game ~scores:[ 0.94; 0.94; 0.94 ] () in
  let steps, n = counted steps in
  assert_that (read steps) is_ok;
  assert_that !n (equal_to 1)

let test_low_read_near_the_hint_ends_the_reads _ =
  let steps, _, _ = fake_game ~scores:[ 0.5; 0.9; 0.9 ] () in
  let steps, n = counted steps in
  assert_that (read steps)
    (is_ok_and_holds (equal_to Position.{ x = 100.; y = 200. }));
  assert_that !n (equal_to 1)

(* 09.09 runs 6 to 8: a weak read came back the same three times. The
   near reads stop at two; the one wide read under the bar adds a third. *)
let test_repeated_weak_read_stops_at_two _ =
  let steps, _, _ = fake_game ~scores:[ 0.3; 0.3; 0.6; 0.9 ] () in
  let steps, n = counted steps in
  assert_that (read steps)
    (is_error_and_holds (equal_to "map_position_not_read"));
  assert_that !n (equal_to 3)

let test_stuck_rotating_fails_after_closing _ =
  let steps, _, stage =
    fake_game ~view:Rotating ~stuck:true ~scores:[ 0.94 ] ()
  in
  assert_that (read steps) (is_error_and_holds (equal_to "map_failed"));
  assert_bool "back in the overworld" (!stage = Overworld)

let test_map_that_never_opens _ =
  let steps, pressed, _ = fake_game ~opens:false ~scores:[ 0.94 ] () in
  assert_that (read steps) (is_error_and_holds (equal_to "map_failed"));
  assert_that (pressed ()) (equal_to ~printer:buttons [ Wire.Y; Y ])

(* A wild battle that starts as the map check begins (12.99 testing-37: the
   overworld gone 0.8 s before Y) gets no Y: the map check fails at once, and
   the walk's next look finds the battle and fights it. *)
let test_battle_before_y_gets_no_press _ =
  let steps, pressed, _ =
    fake_game ~battle_after_presses:0 ~scores:[ 0.94 ] ()
  in
  assert_that (read steps) (is_error_and_holds (equal_to "map_failed"));
  assert_that (pressed ()) (equal_to ~printer:buttons [])

(* A wild battle that starts with the first Y gets no second one: on the
   battle's menu Y opens a status view no reader knows, which hid the menu
   from the walk's look until its deadline took the battle for the talk. *)
let test_battle_after_y_gets_no_second_y _ =
  let steps, pressed, _ =
    fake_game ~battle_after_presses:1 ~scores:[ 0.94 ] ()
  in
  assert_that (read steps) (is_error_and_holds (equal_to "map_failed"));
  assert_that (pressed ()) (equal_to ~printer:buttons [ Wire.Y ])

(* A wild battle that starts as the map closes (a crowded cave) gets no more B:
   the read stands, and the walk fights the battle, where ten B presses on
   its menu failed the walk as overworld_failed. *)
let test_battle_as_the_map_closes_gets_no_more_b _ =
  let steps, pressed, _ =
    fake_game ~battle_after_presses:4 ~scores:[ 0.94 ] ()
  in
  assert_that (read steps)
    (is_ok_and_holds (equal_to Position.{ x = 100.; y = 200. }));
  assert_that (pressed ()) (equal_to ~printer:buttons [ Wire.Y; ZR; ZR; B ])

let () =
  run_test_tt_main
    ("map_check"
    >::: [
           "reads and closes" >:: test_reads_and_closes;
           "rotating view clicked fixed" >:: test_rotating_view_clicked_fixed;
           "tutorial page turned" >:: test_tutorial_page_turned;
           "a battle as the map closes gets no more B"
           >:: test_battle_as_the_map_closes_gets_no_more_b;
           "no tutorial watch on a plain map"
           >:: test_no_tutorial_watch_on_a_plain_map;
           "weak reads read again" >:: test_weak_reads_read_again;
           "no read fails after closing" >:: test_no_read_fails_after_closing;
           "wide read over the bar stands"
           >:: test_wide_read_over_the_bar_stands;
           "a low read near the hint stands"
           >:: test_low_read_near_the_hint_stands;
           "a read at the band edge near the hint stands"
           >:: test_band_edge_read_near_the_hint_stands;
           "a low read far from the hint fails"
           >:: test_low_read_far_from_the_hint_fails;
           "a window read far from the hint stands"
           >:: test_window_read_far_from_the_hint_stands;
           "a window read at the least score stands"
           >:: test_window_read_at_the_least_score_stands;
           "a window read outside the window fails"
           >:: test_window_read_outside_the_window_fails;
           "a good read ends the reads" >:: test_good_read_ends_the_reads;
           "a low read near the hint ends the reads"
           >:: test_low_read_near_the_hint_ends_the_reads;
           "a repeated weak read stops at two"
           >:: test_repeated_weak_read_stops_at_two;
           "stuck rotating fails after closing"
           >:: test_stuck_rotating_fails_after_closing;
           "map that never opens" >:: test_map_that_never_opens;
           "a battle before Y gets no press"
           >:: test_battle_before_y_gets_no_press;
           "a battle after Y gets no second Y"
           >:: test_battle_after_y_gets_no_second_y;
         ])
