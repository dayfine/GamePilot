open OUnit2
open Matchers
module Scene = Swsh_autostory.Max_lair_explanation

let overworld : Scene.screen =
  {
    explanation_question = false;
    advance_arrow = false;
    yes_selected = false;
    dialog = false;
    main_menu = false;
    adventure_objective = false;
  }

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
  let result = Scene.run steps in
  (result, List.rev !presses)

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
  let question =
    {
      overworld with
      explanation_question = true;
      advance_arrow = true;
      dialog = true;
    }
  in
  let dialog = { overworld with dialog = true } in
  let finish =
    { overworld with main_menu = true; adventure_objective = true }
  in
  let result, presses =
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
  assert_that result (is_ok_and_holds (equal_to ~printer:(fun () -> "()") ()));
  assert_presses Wire.[ A; A; A; B; B; B; X; B ] presses

let test_different_question _ =
  let adventure_invitation =
    { overworld with yes_selected = true; dialog = true }
  in
  let result, presses = fake_game_steps [ overworld; adventure_invitation ] in
  assert_failed "explanation_question_missing" result;
  assert_presses Wire.[ A ] presses

let test_question_still_printing _ =
  let question =
    { overworld with explanation_question = true; dialog = true }
  in
  let result, presses = fake_game_steps [ overworld; question ] in
  assert_failed "explanation_question_missing" result;
  assert_presses Wire.[ A ] presses

let test_missed_interaction _ =
  let ready =
    {
      overworld with
      explanation_question = true;
      advance_arrow = true;
      dialog = true;
    }
  in
  let finish =
    { overworld with main_menu = true; adventure_objective = true }
  in
  let result, presses =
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
  assert_that result (is_ok_and_holds (equal_to ~printer:(fun () -> "()") ()));
  assert_presses Wire.[ A; A; A; A; B ] presses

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
           "console wire replay" >:: test_console_replay;
           "wait for the advance arrow" >:: test_question_still_printing;
           "a different question is never confirmed" >:: test_different_question;
         ])
