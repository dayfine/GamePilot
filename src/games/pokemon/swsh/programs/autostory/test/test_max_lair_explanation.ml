open OUnit2
open Matchers
module Scene = Swsh_autostory.Dialogue_control

let overworld : Scene.screen =
  {
    question_ready = false;
    yes_selected = false;
    dialog = false;
    main_menu = false;
    objective_shown = false;
  }

(* Each controller press advances the scripted observation. Reads and waits
   leave it in place so a missing prompt reaches the timeout. *)
let fake_game_steps screens =
  let clock = ref 0. in
  let remaining = ref screens in
  let presses = ref [] in
  let read_screen () = List.hd !remaining in
  let advance_screen () =
    match !remaining with _ :: (_ :: _ as rest) -> remaining := rest | _ -> ()
  in
  let submit =
    List.iter (function
      | Wire.Press { buttons; hold_ms; cooldown_ms; _ } ->
          presses := List.rev_append buttons !presses;
          clock := !clock +. float_of_int (hold_ms + cooldown_ms);
          advance_screen ()
      | Wire.Wait { wait_ms } -> clock := !clock +. float_of_int wait_ms)
  in
  let close_menu () =
    presses := Wire.B :: !presses;
    Ok ()
  in
  let steps : Scene.game_steps =
    { read_screen; submit; now = (fun () -> !clock); close_menu }
  in
  (steps, fun () -> List.rev !presses)

let explain steps ~retry_turn =
  let ( let* ) = Result.bind in
  let* () = Scene.talk_to_choice steps ~retry_turn in
  let* () = Scene.answer_yes steps in
  Scene.scene steps

let assert_failed expected result =
  let code (cause : Engine_run.Failure.cause) = cause.code in
  assert_that
    (Result.map_error code result)
    (is_error_and_holds (equal_to ~printer:Fun.id expected))

let assert_presses expected presses =
  let printer buttons =
    List.map Wire.string_of_button buttons |> String.concat ", "
  in
  assert_that presses (equal_to ~printer expected)

let test_explanation _ =
  let question = { overworld with question_ready = true; dialog = true } in
  let dialog = { overworld with dialog = true } in
  let finish = { overworld with main_menu = true; objective_shown = true } in
  let steps, pressed =
    fake_game_steps
      [
        overworld;
        question;
        { question with yes_selected = true };
        dialog;
        overworld;
        overworld;
        overworld;
        finish;
      ]
  in
  let result = explain steps ~retry_turn:None in
  assert_that result (is_ok_and_holds (equal_to ~printer:(fun () -> "()") ()));
  assert_presses Wire.[ A; A; A; B; B; B; X; B ] (pressed ())

let test_different_question _ =
  let adventure_invitation = { overworld with dialog = true } in
  let steps, pressed = fake_game_steps [ overworld; adventure_invitation ] in
  let retry_turn =
    Some Engine_rules.Stick_leg.{ angle_deg = 330.; walk_ms = 150 }
  in
  let result = Scene.talk_to_choice steps ~retry_turn in
  assert_failed "expected_question_missing" result;
  assert_presses Wire.[ A ] (pressed ())

let test_question_still_printing _ =
  let question = { overworld with dialog = true } in
  let steps, pressed = fake_game_steps [ overworld; question ] in
  let result = Scene.talk_to_choice steps ~retry_turn:None in
  assert_failed "expected_question_missing" result;
  assert_presses Wire.[ A ] (pressed ())

let test_missed_interaction _ =
  let ready = { overworld with question_ready = true; dialog = true } in
  let finish = { overworld with main_menu = true; objective_shown = true } in
  let steps, pressed =
    fake_game_steps
      [
        overworld;
        overworld;
        overworld;
        ready;
        { ready with yes_selected = true };
        finish;
      ]
  in
  let retry_turn =
    Some Engine_rules.Stick_leg.{ angle_deg = 330.; walk_ms = 150 }
  in
  let result = explain steps ~retry_turn in
  assert_that result (is_ok_and_holds (equal_to ~printer:(fun () -> "()") ()));
  assert_presses Wire.[ A; A; A; A; B ] (pressed ())

let test_answer_requires_selected_yes _ =
  let steps, pressed =
    fake_game_steps [ { overworld with question_ready = true; dialog = true } ]
  in
  assert_failed "expected_yes_missing" (Scene.answer_yes steps);
  assert_presses [] (pressed ())

let test_scene_requires_objective _ =
  let steps, pressed =
    fake_game_steps [ { overworld with main_menu = true } ]
  in
  assert_failed "expected_objective_missing" (Scene.scene steps);
  assert_presses [] (pressed ())

(* Console B, 2026-12-04: first verification trial on Shield after the
   advance-arrow fix, before the final verification trial saved. *)
let test_console_replay _ =
  let result =
    Swsh_autostory_series.Runs.replay "max_lair_explanation.wire.jsonl"
      "../plans/01.25-max-lair-explanation.plan.json" []
  in
  assert_that result (is_ok_and_holds (equal_to ~printer:string_of_int 0))

let () =
  run_test_tt_main
    ("max_lair_explanation"
    >::: [
           "explanation stops before starting an adventure" >:: test_explanation;
           "turn back when there is no dialogue" >:: test_missed_interaction;
           "answer requires selected Yes" >:: test_answer_requires_selected_yes;
           "scene requires the objective" >:: test_scene_requires_objective;
           "console wire replay" >:: test_console_replay;
           "wait for the advance arrow" >:: test_question_still_printing;
           "a different question is never confirmed" >:: test_different_question;
         ])
