(* Unit tests for Swsh_autostory.Mash_control and Gym_switch.
   [fake_game_steps] stands in for the Switch daemon and screen readers:
   [read_screen] replays a scripted sequence of [Mash_control.screen] values
   (falling back to a default screen once exhausted), [submit] records pressed
   buttons and advances a synthetic monotonic clock by each command's duration,
   and [close_menu] counts how many times the red X menu was closed. *)

open OUnit2
open Matchers
module Mash = Swsh_autostory.Mash_control
module Dialog = Swsh_readers.Dialog_box
module Fade = Swsh_readers.Fade

let long_timeout_ms = 60_000
let short_timeout_ms = 1_000
let reads_per_failed_probe = 5
let nudges_before_reset = 5
let total_stuck_nudges = 10
let move_select_nudges = 3
let first_down_a_nudge = 6
let first_b_nudge = 8

let quiet_screen : Mash.screen =
  {
    main_menu = false;
    battle_slot = None;
    dialog = Dialog.No_dialog;
    fade = Fade.None;
  }

let battle_screen slot : Mash.screen =
  { quiet_screen with battle_slot = Some slot }

let main_menu_screen : Mash.screen = { quiet_screen with main_menu = true }

let dialog_screen : Mash.screen =
  { quiet_screen with dialog = Dialog.White_dialog }

let fade_screen : Mash.screen = { quiet_screen with fade = Fade.Black }

let failed_probes n =
  List.init (n * reads_per_failed_probe) (fun _ -> quiet_screen)

let open_menu_probe =
  [ quiet_screen; quiet_screen; quiet_screen; main_menu_screen ]

let fake_game_steps ?(fallback = quiet_screen) screens =
  let remaining = ref screens in
  let pressed = ref [] in
  let closed = ref 0 in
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
  let close_menu () =
    incr closed;
    Ok ()
  in
  let steps : Mash.game_steps =
    {
      read_screen;
      submit;
      close_menu;
      now = (fun () -> !clock_ms);
      log = ignore;
    }
  in
  (steps, (fun () -> List.rev !pressed), fun () -> !closed)

let button_list_printer buttons =
  buttons |> List.map Wire.string_of_button |> String.concat ", "

let nudges_after_x buttons =
  let rec split acc current = function
    | [] -> List.rev (List.rev current :: acc)
    | Wire.X :: rest -> split (List.rev current :: acc) [] rest
    | b :: rest -> split acc (b :: current) rest
  in
  match split [] [] buttons with
  | [] -> []
  | _before_first_x :: after_each_x -> after_each_x

let is_ok_unit = is_ok_and_holds (equal_to ~printer:(fun () -> "()") ())

let assert_failure_code code result =
  assert_that
    (Result.map_error
       (fun (cause : Engine_run.Failure.cause) -> cause.code)
       result)
    (is_error_and_holds (equal_to ~printer:Fun.id code))

let test_control_free_closes_menu _ =
  let steps, pressed, closed = fake_game_steps [ main_menu_screen ] in
  assert_that (Mash.control_free steps) (is_ok_and_holds (equal_to true));
  assert_that (closed ()) (equal_to ~printer:string_of_int 1);
  assert_that (pressed ()) (equal_to ~printer:button_list_printer [ Wire.X ])

(* The first read misses and the late look misses too: nothing but X. *)
let test_control_not_free_presses_only_x _ =
  let steps, pressed, closed = fake_game_steps [ quiet_screen; quiet_screen ] in
  assert_that (Mash.control_free steps) (is_ok_and_holds (equal_to false));
  assert_that (closed ()) (equal_to ~printer:string_of_int 0);
  assert_that (pressed ()) (equal_to ~printer:button_list_printer [ Wire.X ])

let test_dialog_to_overworld _ =
  let screens = dialog_screen :: open_menu_probe in
  let steps, pressed, closed = fake_game_steps screens in
  let result =
    Mash.mash_until_overworld steps ~b_after_a:false ~timeout_ms:long_timeout_ms
  in
  assert_that result is_ok_unit;
  assert_that (closed ()) (equal_to ~printer:string_of_int 1);
  assert_that (pressed ())
    (equal_to ~printer:button_list_printer [ Wire.A; Wire.X ])

let test_dialog_and_fade_reset_nudges _ =
  let screens =
    failed_probes nudges_before_reset
    @ [ dialog_screen ]
    @ failed_probes nudges_before_reset
    @ [ fade_screen ]
    @ failed_probes nudges_before_reset
    @ open_menu_probe
  in
  let steps, pressed, closed = fake_game_steps screens in
  let result =
    Mash.mash_until_overworld steps ~b_after_a:false ~timeout_ms:long_timeout_ms
  in
  let buttons = pressed () in
  assert_that result is_ok_unit;
  assert_that (closed ()) (equal_to ~printer:string_of_int 1);
  assert_that
    (List.mem Wire.Down buttons)
    (equal_to ~printer:string_of_bool
       ~msg:"Down never pressed when nudges reset" false);
  assert_that (List.mem Wire.B buttons)
    (equal_to ~printer:string_of_bool ~msg:"B never pressed when nudges reset"
       false)

(* The X menu drawn only after the probe's first read: no A goes into it. *)
let test_late_menu_after_x _ =
  let screens =
    [ quiet_screen; quiet_screen; quiet_screen; quiet_screen; main_menu_screen ]
  in
  let steps, pressed, closed = fake_game_steps screens in
  let result =
    Mash.mash_until_overworld steps ~b_after_a:false ~timeout_ms:long_timeout_ms
  in
  assert_that result is_ok_unit;
  assert_that (closed ()) (equal_to ~printer:string_of_int 1);
  assert_that (pressed ()) (equal_to ~printer:button_list_printer [ Wire.X ])

let test_stuck_nudge_schedule _ =
  let screens = failed_probes total_stuck_nudges @ open_menu_probe in
  let steps, pressed, closed = fake_game_steps screens in
  let result =
    Mash.mash_until_overworld steps ~b_after_a:false ~timeout_ms:long_timeout_ms
  in
  let nudges = nudges_after_x (pressed ()) in
  assert_that result is_ok_unit;
  assert_that (closed ()) (equal_to ~printer:string_of_int 1);
  for i = 0 to first_down_a_nudge - 1 do
    assert_that (List.nth nudges i)
      (equal_to ~printer:button_list_printer [ Wire.A ])
  done;
  assert_that
    (List.nth nudges first_down_a_nudge)
    (equal_to ~printer:button_list_printer [ Wire.Down; Wire.A ]);
  assert_that
    (List.nth nudges (first_down_a_nudge + 1))
    (equal_to ~printer:button_list_printer [ Wire.A ]);
  assert_that
    (List.nth nudges first_b_nudge)
    (equal_to ~printer:button_list_printer [ Wire.B ]);
  assert_that
    (List.nth nudges (first_b_nudge + 1))
    (equal_to ~printer:button_list_printer [ Wire.A ])

let test_timeout _ =
  let steps, _pressed, closed = fake_game_steps [] in
  let result =
    Mash.mash_until_overworld steps ~b_after_a:false
      ~timeout_ms:short_timeout_ms
  in
  assert_failure_code "mash_timeout" result;
  assert_that (closed ()) (equal_to ~printer:string_of_int 0)

let test_closed_loop_move_three _ =
  let screens =
    [ battle_screen 0; quiet_screen ]
    @ failed_probes move_select_nudges
    @ [ battle_screen 0 ]
    @ open_menu_probe
  in
  let steps, pressed, closed = fake_game_steps screens in
  let result =
    Mash.mash_until_overworld steps ~b_after_a:false ~timeout_ms:long_timeout_ms
  in
  let buttons = pressed () in
  let nudges = nudges_after_x buttons in
  assert_that result is_ok_unit;
  assert_that (closed ()) (equal_to ~printer:string_of_int 1);
  (* Turn 1 opens move menu on Some 0 -> None, selects Move 3 (Down; Down; A). *)
  let before_first_x =
    let rec take acc = function
      | [] | Wire.X :: _ -> List.rev acc
      | b :: rest -> take (b :: acc) rest
    in
    take [] buttons
  in
  assert_that before_first_x
    (equal_to ~printer:button_list_printer
       [ Wire.A; Wire.Down; Wire.Down; Wire.A ]);
  (* While in battle (picked_move = true), the first [move_select_nudges]
     failed X probes press only A. *)
  for i = 0 to move_select_nudges - 2 do
    assert_that (List.nth nudges i)
      (equal_to ~printer:button_list_printer [ Wire.A ])
  done;
  (* Turn 2 on Some 0 presses A once without re-sending Down; Down; A. *)
  assert_that
    (List.nth nudges (move_select_nudges - 1))
    (equal_to ~printer:button_list_printer [ Wire.A; Wire.A ])

let test_faint_switch_recovery_after_picked_move _ =
  let screens =
    [ battle_screen 0; quiet_screen ]
    @ failed_probes total_stuck_nudges
    @ open_menu_probe
  in
  let steps, pressed, closed = fake_game_steps screens in
  let result =
    Mash.mash_until_overworld steps ~b_after_a:true ~timeout_ms:long_timeout_ms
  in
  let nudges = nudges_after_x (pressed ()) in
  assert_that result is_ok_unit;
  assert_that (closed ()) (equal_to ~printer:string_of_int 1);
  (* First 3 quiet probes after picked_move press A even with b_after_a=true. *)
  for i = 0 to move_select_nudges - 1 do
    assert_that (List.nth nudges i)
      (equal_to ~printer:button_list_printer [ Wire.A ])
  done;
  (* Once nudges >= 3, nudge_stuck takes over: btn (B) before recovery,
     then Down; A at first_down_a_nudge to recover a faint-switch screen. *)
  for i = move_select_nudges to first_down_a_nudge - 1 do
    assert_that (List.nth nudges i)
      (equal_to ~printer:button_list_printer [ Wire.B ])
  done;
  assert_that
    (List.nth nudges first_down_a_nudge)
    (equal_to ~printer:button_list_printer [ Wire.Down; Wire.A ])

let test_flee_wild_battle _ =
  let screens = [ battle_screen 0; battle_screen 3 ] @ open_menu_probe in
  let steps, pressed, closed = fake_game_steps screens in
  let result =
    Mash.mash_until_overworld ~flee:true steps ~b_after_a:false
      ~timeout_ms:long_timeout_ms
  in
  assert_that result is_ok_unit;
  assert_that (closed ()) (equal_to ~printer:string_of_int 1);
  assert_that (pressed ())
    (equal_to ~printer:button_list_printer [ Wire.Up; Wire.A; Wire.X ])

let test_flee_trainer_fallback _ =
  let screens =
    [
      battle_screen 0;
      battle_screen 3;
      battle_screen 3;
      battle_screen 3;
      battle_screen 0;
      quiet_screen;
    ]
    @ open_menu_probe
  in
  let steps, pressed, closed = fake_game_steps screens in
  let result =
    Mash.mash_until_overworld ~flee:true steps ~b_after_a:false
      ~timeout_ms:long_timeout_ms
  in
  assert_that result is_ok_unit;
  assert_that (closed ()) (equal_to ~printer:string_of_int 1);
  assert_that (pressed ())
    (equal_to ~printer:button_list_printer
       [
         Wire.Up;
         Wire.A;
         Wire.A;
         Wire.Down;
         Wire.A;
         Wire.Down;
         Wire.Down;
         Wire.A;
         Wire.X;
       ])

let test_talk_until_battle_stops_at_battle _ =
  let screens = [ dialog_screen; dialog_screen; battle_screen 0 ] in
  let steps, pressed, closed = fake_game_steps screens in
  let result = Mash.talk ~until_battle:true steps ~timeout_ms:long_timeout_ms in
  assert_that result is_ok_unit;
  assert_that (closed ()) (equal_to ~printer:string_of_int 0);
  (* A to talk, A through the dialog, nothing on the battle menu. *)
  assert_that (pressed ())
    (equal_to ~printer:button_list_printer [ Wire.A; Wire.A ])

let test_talk_until_battle_rejects_overworld _ =
  let screens = [ dialog_screen; dialog_screen ] @ open_menu_probe in
  let steps, pressed, closed = fake_game_steps screens in
  let result = Mash.talk ~until_battle:true steps ~timeout_ms:long_timeout_ms in
  assert_failure_code "battle_not_started" result;
  assert_that (closed ()) (equal_to ~printer:string_of_int 1);
  assert_that (pressed ())
    (equal_to ~printer:button_list_printer [ Wire.A; Wire.A; Wire.X ])

let test_talk_until_battle_rejects_open_main_menu _ =
  let screens = [ dialog_screen; main_menu_screen ] in
  let steps, pressed, closed = fake_game_steps screens in
  let result = Mash.talk ~until_battle:true steps ~timeout_ms:long_timeout_ms in
  assert_failure_code "battle_not_started" result;
  assert_that (closed ()) (equal_to ~printer:string_of_int 1);
  assert_that (pressed ()) (equal_to ~printer:button_list_printer [ Wire.A ])

let test_talk_until_battle_stops_during_probe _ =
  let screens =
    [
      dialog_screen;
      dialog_screen;
      quiet_screen;
      quiet_screen;
      quiet_screen;
      battle_screen 0;
    ]
  in
  let steps, pressed, closed = fake_game_steps screens in
  let result = Mash.talk ~until_battle:true steps ~timeout_ms:long_timeout_ms in
  assert_that result is_ok_unit;
  assert_that (closed ()) (equal_to ~printer:string_of_int 0);
  assert_that (pressed ())
    (equal_to ~printer:button_list_printer [ Wire.A; Wire.A; Wire.X ])

let test_talk_fights_battle_by_default _ =
  let screens =
    [ dialog_screen; battle_screen 3; battle_screen 0 ] @ open_menu_probe
  in
  let steps, pressed, _closed = fake_game_steps screens in
  let result = Mash.talk steps ~timeout_ms:long_timeout_ms in
  assert_that result is_ok_unit;
  assert_that
    (List.mem Wire.Down (pressed ()))
    (equal_to ~printer:string_of_bool ~msg:"navigated the battle menu" true)

let test_talk_no_text _ =
  let steps, _pressed, _closed = fake_game_steps [] in
  let result = Mash.talk ~until_battle:true steps ~timeout_ms:long_timeout_ms in
  assert_failure_code "talk_no_text" result

(* A dialog that opens 4 s after A: past talk's default wait. *)
let slow_open_screens = List.init 16 (fun _ -> quiet_screen) @ [ dialog_screen ]
let slow_open_timeout_ms = 10_000

let test_talk_default_wait_misses_slow_open _ =
  let steps, _pressed, _closed = fake_game_steps slow_open_screens in
  let result = Mash.talk steps ~timeout_ms:long_timeout_ms in
  assert_failure_code "talk_no_text" result

let test_talk_longer_wait_catches_slow_open _ =
  let steps, _pressed, closed =
    fake_game_steps (slow_open_screens @ open_menu_probe)
  in
  let result =
    Mash.talk ~open_timeout_ms:slow_open_timeout_ms steps
      ~timeout_ms:long_timeout_ms
  in
  assert_that result is_ok_unit;
  assert_that (closed ()) (equal_to ~printer:string_of_int 1)

let test_await_scene_presses_nothing_before_text _ =
  let screens = slow_open_screens @ [ dialog_screen; battle_screen 0 ] in
  let steps, pressed, _closed = fake_game_steps screens in
  let result =
    Mash.await_scene ~until_battle:true ~open_timeout_ms:slow_open_timeout_ms
      steps ~timeout_ms:long_timeout_ms
  in
  assert_that result is_ok_unit;
  (* Only the A through the dialog once it shows. *)
  assert_that (pressed ()) (equal_to ~printer:button_list_printer [ Wire.A ])

let test_await_scene_fails_without_text _ =
  let steps, pressed, _closed = fake_game_steps [] in
  let result =
    Mash.await_scene ~until_battle:true ~open_timeout_ms:slow_open_timeout_ms
      steps ~timeout_ms:long_timeout_ms
  in
  assert_failure_code "scene_no_text" result;
  assert_that (pressed ()) (equal_to ~printer:button_list_printer [])

(* A battle against a lead whose moves may be out of PP. [read_screen] shows
   the battle menu on Fight, the move list (no reader: a quiet screen), the
   game's "no PP left" box, a turn's narration or, once the foe is down, the
   overworld. A opens the list on the move used last, picks the move under the
   cursor (refused when it has no PP) or closes the box, back to the list;
   Down moves the cursor. A turn shows [narration] dialog reads, then the
   battle menu slides in ([Menu_coming]): the A that answers the last box does
   not reach it. *)
type battle_phase =
  | Menu
  | Menu_coming
  | Moves
  | No_pp
  | Narration of int
  | Won
  | X_menu

let move_count = 4
let narration_reads = 6

type battle = {
  mutable phase : battle_phase;
  mutable cursor : int;
  mutable last_used : int;
  mutable turns_left : int;
  mutable tried : int list;
  has_pp : bool array;
  narration : int;
}

let battle_read b () =
  match b.phase with
  | Menu -> battle_screen 0
  | Menu_coming ->
      b.phase <- Menu;
      battle_screen 0
  | Moves | Won -> quiet_screen
  | No_pp -> dialog_screen
  | X_menu -> main_menu_screen
  | Narration n ->
      b.phase <-
        (if n > 1 then Narration (n - 1)
         else if b.turns_left > 0 then Menu_coming
         else Won);
      { quiet_screen with dialog = Dialog.Black_dialog }

let pick_move b =
  b.tried <- b.cursor :: b.tried;
  if b.has_pp.(b.cursor) then (
    b.last_used <- b.cursor;
    b.turns_left <- b.turns_left - 1;
    b.phase <- Narration b.narration)
  else b.phase <- No_pp

let battle_press b = function
  | Wire.A -> (
      match b.phase with
      | Menu ->
          b.cursor <- b.last_used;
          b.phase <- Moves
      | Moves -> pick_move b
      | No_pp -> b.phase <- Moves
      | _ -> ())
  | Wire.Down when b.phase = Moves -> b.cursor <- (b.cursor + 1) mod move_count
  | Wire.X when b.phase = Won -> b.phase <- X_menu
  | _ -> ()

let battle_steps ?(narration = narration_reads) ?(turns = 1) ~last_used has_pp =
  let b =
    {
      phase = Menu;
      cursor = last_used;
      last_used;
      turns_left = turns;
      tried = [];
      has_pp;
      narration;
    }
  in
  let steps, pressed, closed = fake_game_steps [] in
  let submit cmds =
    steps.submit cmds;
    List.iter
      (function
        | Wire.Press { buttons; _ } -> List.iter (battle_press b) buttons
        | Wire.Wait _ -> ())
      cmds
  in
  ( { steps with read_screen = battle_read b; submit },
    (fun () -> List.rev b.tried),
    pressed,
    closed )

let int_list_printer l = String.concat ", " (List.map string_of_int l)

let assert_battle_won ~tried ~expected (result, closed) =
  assert_that result is_ok_unit;
  assert_that (closed ()) (equal_to ~printer:string_of_int 1);
  assert_that (tried ()) (equal_to ~printer:int_list_printer expected)

(* The first pick (two down from the move used last) and the one after it are
   out of PP, and the list stays up after each refusal: the mash steps down
   past both, wrapping round, to the first move. *)
let test_no_pp_move_list_stays _ =
  let steps, tried, _pressed, closed =
    battle_steps ~last_used:0 [| true; true; false; false |]
  in
  let result =
    Mash.mash_until_overworld steps ~b_after_a:false ~timeout_ms:long_timeout_ms
  in
  assert_battle_won ~tried ~expected:[ 2; 2; 3; 3; 0 ] (result, closed)

(* Short turns (a one-hit KO: one to three narration reads, then the battle
   menu) are not refusals either: no Down past the first pick's two. *)
let test_short_turns_keep_cursor _ =
  List.iter
    (fun narration ->
      let steps, tried, pressed, closed =
        battle_steps ~narration ~turns:4 ~last_used:0
          [| true; true; true; true |]
      in
      let result =
        Mash.mash_until_overworld steps ~b_after_a:false
          ~timeout_ms:long_timeout_ms
      in
      assert_battle_won ~tried ~expected:[ 2; 2; 2; 2 ] (result, closed);
      assert_that
        (List.length (List.filter (( = ) Wire.Down) (pressed ())))
        (equal_to ~printer:string_of_int
           ~msg:(Printf.sprintf "Downs with %d narration reads" narration)
           2))
    [ 1; 2; 3 ]

(* Turns with full narration are not refusals: the move picked first is kept. *)
let test_moves_with_pp_keep_cursor _ =
  let steps, tried, pressed, closed =
    battle_steps ~turns:3 ~last_used:0 [| true; true; true; true |]
  in
  let result =
    Mash.mash_until_overworld steps ~b_after_a:false ~timeout_ms:long_timeout_ms
  in
  assert_battle_won ~tried ~expected:[ 2; 2; 2 ] (result, closed);
  assert_that
    (List.length (List.filter (( = ) Wire.Down) (pressed ())))
    (equal_to ~printer:string_of_int ~msg:"only the first pick's two Downs" 2)

(* Gym_switch's steps over [fake_game_steps]: [tilt] stands in for the stick and
   records each (heading, ms) tilt instead of moving the player. *)
let switch_steps mash =
  let tilts = ref [] in
  let tilt heading ms =
    tilts := (heading, ms) :: !tilts;
    Ok ()
  in
  ({ Swsh_autostory.Gym_switch.mash; tilt }, fun () -> List.rev !tilts)

let sweep_east : Swsh_autostory.Gym_switch.sweep =
  { heading_deg = 90.; step_ms = 60; tries = 3 }

let test_switch_missed _ =
  let mash, pressed, closed = fake_game_steps [ main_menu_screen ] in
  let steps, tilts = switch_steps mash in
  let result =
    Swsh_autostory.Gym_switch.press steps Swsh_autostory.Gym_switch.no_sweep
      ~timeout_ms:long_timeout_ms
  in
  assert_failure_code "switch_not_pressed" result;
  assert_that (closed ()) (equal_to ~printer:string_of_int 1);
  assert_that (List.length (tilts ())) (equal_to ~printer:string_of_int 1);
  assert_that (pressed ())
    (equal_to ~printer:button_list_printer [ Wire.A; Wire.X ])

let test_switch_pressed_waits_out_pan _ =
  let screens = (quiet_screen :: failed_probes 2) @ open_menu_probe in
  let mash, pressed, closed = fake_game_steps screens in
  let steps, _ = switch_steps mash in
  let result =
    Swsh_autostory.Gym_switch.press steps sweep_east ~timeout_ms:long_timeout_ms
  in
  assert_that result is_ok_unit;
  assert_that (closed ()) (equal_to ~printer:string_of_int 1);
  assert_that
    (List.filter (( = ) Wire.A) (pressed ()))
    (equal_to ~printer:button_list_printer [ Wire.A ])

let test_switch_sweeps_after_miss _ =
  let screens = [ main_menu_screen; quiet_screen ] @ open_menu_probe in
  let mash, _, closed = fake_game_steps screens in
  let steps, tilts = switch_steps mash in
  let result =
    Swsh_autostory.Gym_switch.press steps sweep_east ~timeout_ms:long_timeout_ms
  in
  assert_that result is_ok_unit;
  assert_that (closed ()) (equal_to ~printer:string_of_int 2);
  assert_that
    (List.map fst (tilts ()))
    (equal_to
       ~printer:(fun l -> String.concat ", " (List.map string_of_float l))
       [ 0.; 180.; 90.; 0. ])

let test_switch_gives_up_after_tries _ =
  let mash, _, closed = fake_game_steps ~fallback:main_menu_screen [] in
  let steps, tilts = switch_steps mash in
  let result =
    Swsh_autostory.Gym_switch.press steps sweep_east ~timeout_ms:long_timeout_ms
  in
  assert_failure_code "switch_not_pressed" result;
  assert_that (closed ()) (equal_to ~printer:string_of_int 3);
  assert_that
    (List.map fst (tilts ()))
    (equal_to
       ~printer:(fun l -> String.concat ", " (List.map string_of_float l))
       [ 0.; 180.; 90.; 0.; 180.; 270.; 0. ])

let () =
  run_test_tt_main
    ("swsh_mash_control"
    >::: [
           "dialog to overworld" >:: test_dialog_to_overworld;
           "dialog and fade reset nudges" >:: test_dialog_and_fade_reset_nudges;
           "late menu after X" >:: test_late_menu_after_x;
           "stuck nudge schedule" >:: test_stuck_nudge_schedule;
           "timeout" >:: test_timeout;
           "closed-loop move 3 and battle nudge suppression"
           >:: test_closed_loop_move_three;
           "faint-switch recovery after picked_move"
           >:: test_faint_switch_recovery_after_picked_move;
           "flee wild battle" >:: test_flee_wild_battle;
           "flee trainer fallback" >:: test_flee_trainer_fallback;
           "no-PP move, list stays" >:: test_no_pp_move_list_stays;
           "short turns keep the cursor" >:: test_short_turns_keep_cursor;
           "moves with PP keep the cursor" >:: test_moves_with_pp_keep_cursor;
           "talk until battle stops at battle"
           >:: test_talk_until_battle_stops_at_battle;
           "await_scene presses nothing before text"
           >:: test_await_scene_presses_nothing_before_text;
           "await_scene fails without text"
           >:: test_await_scene_fails_without_text;
           "talk until battle rejects overworld"
           >:: test_talk_until_battle_rejects_overworld;
           "talk until battle rejects open main menu"
           >:: test_talk_until_battle_rejects_open_main_menu;
           "talk until battle stops during probe"
           >:: test_talk_until_battle_stops_during_probe;
           "talk fights battle by default"
           >:: test_talk_fights_battle_by_default;
           "control free closes menu" >:: test_control_free_closes_menu;
           "control not free presses only X"
           >:: test_control_not_free_presses_only_x;
           "talk no text" >:: test_talk_no_text;
           "talk default wait misses slow open"
           >:: test_talk_default_wait_misses_slow_open;
           "talk longer wait catches slow open"
           >:: test_talk_longer_wait_catches_slow_open;
           "switch missed" >:: test_switch_missed;
           "switch pressed waits out pan" >:: test_switch_pressed_waits_out_pan;
           "switch sweeps after miss" >:: test_switch_sweeps_after_miss;
           "switch gives up after tries" >:: test_switch_gives_up_after_tries;
         ])
