(* Sv_autostory.Story_walk: continuous [Effects.race]-based [race_until_dialog]
   walks (forward default, custom stick direction, [Directional_spam_a], early
   exit when dialog is already shown, and timeout [walk_failed]).

   Fakes: [fake_game_steps] returns a scripted initial screen and records any
   [race] command batch sent without touching the daemon. *)

open OUnit2
open Matchers
module SW = Sv_autostory.Story_walk

let fake_game_steps ~initial_dialog =
  let steps : SW.game_steps =
    {
      read_screen =
        (fun () -> { dialog = initial_dialog; overworld = not initial_dialog });
      submit =
        (fun _ -> assert_failure "race_until_dialog should not call submit");
      now = (fun () -> 0.);
      failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
    }
  in
  steps

let test_already_in_dialog _ =
  let raced = ref false in
  let race _ ~stop:_ =
    raced := true;
    true
  in
  let res =
    SW.race_until_dialog ~race
      (fake_game_steps ~initial_dialog:true)
      Directional ~limit_ms:5_000
  in
  assert_that res (equal_to (Ok ()));
  assert_that !raced (equal_to false)

let test_directional_stops_on_dialog _ =
  let seen = ref [] in
  let race cs ~stop =
    seen := cs;
    assert_that (stop SW.{ dialog = false; overworld = true }) (equal_to false);
    assert_that (stop SW.{ dialog = true; overworld = false }) (equal_to true);
    true
  in
  let res =
    SW.race_until_dialog ~stick:(0., -1.) ~race
      (fake_game_steps ~initial_dialog:false)
      Directional ~limit_ms:10_000
  in
  assert_that res (equal_to (Ok ()));
  assert_that (List.length !seen) (equal_to ~printer:string_of_int 1)

let test_spam_a_and_timeout _ =
  let seen = ref [] in
  let race cs ~stop:_ =
    seen := cs;
    false
  in
  let res =
    SW.race_until_dialog ~race
      (fake_game_steps ~initial_dialog:false)
      Directional_spam_a ~limit_ms:1_600
  in
  assert_bool "multiple A-tap commands" (List.length !seen >= 20);
  match res with
  | Ok () -> assert_failure "expected walk_failed"
  | Error (c : Engine_run.Failure.cause) ->
      assert_that c.code (equal_to "walk_failed")

let () =
  run_test_tt_main
    ("SV story_walk"
    >::: [
           "already in dialog skips race" >:: test_already_in_dialog;
           "directional sends one continuous hold and stops on dialog"
           >:: test_directional_stops_on_dialog;
           "spam_a sends continuous taps and returns walk_failed on timeout"
           >:: test_spam_a_and_timeout;
         ])
