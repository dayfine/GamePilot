(* Unit tests for Swsh_autostory.Menu_control.enter_save.
   [fake_game_steps] stands in for the Switch title screen and overworld X menu
   probes: it advances a simulated clock on each Wait/Press command, records
   every button press with its timestamp, and toggles [main_menu] on X/B once
   the simulated game reaches the overworld. *)

open OUnit2
open Matchers
module Menu = Swsh_autostory.Menu_control

type button_event = { at_ms : int; button : string } [@@deriving show]

let button_name = function
  | Wire.A -> "A"
  | Wire.B -> "B"
  | Wire.X -> "X"
  | _ -> "OTHER"

let fake_game_steps ~overworld_at_ms ~close_succeeds () =
  let now_ms = ref 0 in
  let menu_open = ref false in
  let presses = ref [] in
  let apply_cmd = function
    | Wire.Wait { wait_ms } -> now_ms := !now_ms + wait_ms
    | Wire.Press { buttons; hold_ms; cooldown_ms; _ } ->
        List.iter
          (fun b ->
            presses := { at_ms = !now_ms; button = button_name b } :: !presses;
            match b with
            | Wire.X when !now_ms >= overworld_at_ms -> menu_open := true
            | Wire.B when close_succeeds -> menu_open := false
            | _ -> ())
          buttons;
        now_ms := !now_ms + hold_ms + cooldown_ms
  in
  let steps : Menu.game_steps =
    {
      read_screen =
        (fun () ->
          {
            main_menu = !menu_open;
            save_screen = Swsh_readers.Save_screen.Not_shown;
          });
      submit = List.iter apply_cmd;
      now = (fun () -> float_of_int !now_ms);
      log = ignore;
    }
  in
  (steps, presses)

let test_reaches_overworld_on_first_x_probe _ =
  let steps, presses =
    fake_game_steps ~overworld_at_ms:14_000 ~close_succeeds:true ()
  in
  let res = Menu.enter_save steps in
  assert_that res (is_ok_and_holds (equal_to ~printer:(fun () -> "()") ()));
  let events = List.rev !presses in
  let buttons = List.map (fun e -> e.button) events in
  assert_that buttons
    (equal_to ~printer:[%show: string list]
       ~msg:"pulses A during boot then X and B once in overworld"
       [ "A"; "A"; "A"; "X"; "B" ]);
  let first_x = List.find (fun e -> e.button = "X") events in
  assert_that (first_x.at_ms >= 14_000)
    (equal_to ~printer:string_of_bool ~msg:"X is not probed before 14 s" true)

let test_retries_a_until_overworld_ready _ =
  let steps, presses =
    fake_game_steps ~overworld_at_ms:18_000 ~close_succeeds:true ()
  in
  let res = Menu.enter_save steps in
  assert_that res (is_ok_and_holds (equal_to ~printer:(fun () -> "()") ()));
  let buttons = List.map (fun e -> e.button) (List.rev !presses) in
  assert_that buttons
    (equal_to ~printer:[%show: string list]
       ~msg:"first X misses, pulses A again, second X opens menu and B closes"
       [ "A"; "A"; "A"; "X"; "A"; "X"; "B" ])

let test_times_out_when_overworld_never_reached _ =
  let steps, _ =
    fake_game_steps ~overworld_at_ms:999_999 ~close_succeeds:true ()
  in
  let res = Menu.enter_save steps in
  match res with
  | Ok () -> assert_failure "expected enter_save_timeout"
  | Error (c : Engine_run.Failure.cause) ->
      assert_that c.code
        (equal_to ~printer:Fun.id ~msg:"timeout failure code"
           "enter_save_timeout")

let test_fails_when_b_does_not_close_menu _ =
  let steps, _ =
    fake_game_steps ~overworld_at_ms:14_000 ~close_succeeds:false ()
  in
  let res = Menu.enter_save steps in
  match res with
  | Ok () -> assert_failure "expected menu_not_closed"
  | Error (c : Engine_run.Failure.cause) ->
      assert_that c.code
        (equal_to ~printer:Fun.id ~msg:"close menu failure code"
           "menu_not_closed")

let () =
  run_test_tt_main
    ("swsh_enter_save"
    >::: [
           "reaches overworld on first X probe"
           >:: test_reaches_overworld_on_first_x_probe;
           "retries A until overworld ready"
           >:: test_retries_a_until_overworld_ready;
           "times out when overworld never reached"
           >:: test_times_out_when_overworld_never_reached;
           "fails when B does not close menu"
           >:: test_fails_when_b_does_not_close_menu;
         ])
