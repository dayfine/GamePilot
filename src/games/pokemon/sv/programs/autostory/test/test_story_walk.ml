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

let test_enter_door_first_push _ =
  let submits = ref 0 in
  let steps : SW.game_steps =
    {
      read_screen = (fun () -> { dialog = false; overworld = true });
      submit = (fun _ -> incr submits);
      now = (fun () -> 0.);
      failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
    }
  in
  let race _ ~stop =
    assert_that (stop SW.{ dialog = false; overworld = true }) (equal_to false);
    assert_that (stop SW.{ dialog = false; overworld = false }) (equal_to true);
    true
  in
  assert_that (SW.enter_door ~race steps) (equal_to (Ok ()));
  assert_that !submits (equal_to ~printer:string_of_int 0)

let test_enter_door_side_step_and_fail _ =
  let submits = ref 0 in
  let races = ref 0 in
  let steps : SW.game_steps =
    {
      read_screen = (fun () -> { dialog = false; overworld = true });
      submit = (fun _ -> incr submits);
      now = (fun () -> 0.);
      failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
    }
  in
  let race_third _ ~stop:_ =
    incr races;
    !races = 3
  in
  assert_that (SW.enter_door ~race:race_third steps) (equal_to (Ok ()));
  assert_that !submits (equal_to ~printer:string_of_int 2);
  let res = SW.enter_door ~race:(fun _ ~stop:_ -> false) steps in
  match res with
  | Ok () -> assert_failure "expected door_failed"
  | Error (c : Engine_run.Failure.cause) ->
      assert_that c.code (equal_to "door_failed")

let test_mash_race_stops_on_overworld _ =
  let submits = ref 0 in
  let races = ref 0 in
  let seen = ref [] in
  let steps : SW.game_steps =
    {
      read_screen = (fun () -> { dialog = true; overworld = false });
      submit = (fun _ -> incr submits);
      now = (fun () -> 0.);
      failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
    }
  in
  let race cs ~stop =
    incr races;
    seen := cs;
    assert_that (stop SW.{ dialog = true; overworld = false }) (equal_to false);
    assert_that (stop SW.{ dialog = true; overworld = true }) (equal_to false);
    assert_that (stop SW.{ dialog = false; overworld = false }) (equal_to false);
    assert_that (stop SW.{ dialog = false; overworld = true }) (equal_to true);
    true
  in
  let res = SW.mash_until_overworld ~race steps ~limit_ms:10_000 in
  assert_that res (equal_to (Ok ()));
  assert_that !submits (equal_to ~printer:string_of_int 0);
  assert_that !races (equal_to ~printer:string_of_int 1);
  assert_that (List.length !seen > 0) (equal_to true)

let test_mash_race_skips_when_already_overworld _ =
  let submits = ref 0 in
  let races = ref 0 in
  let steps : SW.game_steps =
    {
      read_screen = (fun () -> { dialog = false; overworld = true });
      submit = (fun _ -> incr submits);
      now = (fun () -> 0.);
      failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
    }
  in
  let race _ ~stop:_ =
    incr races;
    true
  in
  let res = SW.mash_until_overworld ~race steps ~limit_ms:10_000 in
  assert_that res (equal_to (Ok ()));
  assert_that !submits (equal_to ~printer:string_of_int 0);
  assert_that !races (equal_to ~printer:string_of_int 0)

let test_mash_race_timeout _ =
  let clock = ref 0. in
  let submits = ref 0 in
  let races = ref 0 in
  let steps : SW.game_steps =
    {
      read_screen = (fun () -> { dialog = false; overworld = false });
      submit = (fun _ -> incr submits);
      now = (fun () -> !clock);
      failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
    }
  in
  let race _ ~stop:_ =
    incr races;
    clock := !clock +. 5_000.;
    false
  in
  let res =
    SW.mash_until_overworld ~race steps ~limit_ms:10_000
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  assert_that !submits (equal_to ~printer:string_of_int 0);
  assert_that !races (equal_to ~printer:string_of_int 2);
  assert_that res
    (is_error_and_holds (equal_to ~printer:Fun.id "overworld_failed"))

let () =
  run_test_tt_main
    ("SV story_walk"
    >::: [
           "already in dialog skips race" >:: test_already_in_dialog;
           "directional sends one continuous hold and stops on dialog"
           >:: test_directional_stops_on_dialog;
           "spam_a sends continuous taps and returns walk_failed on timeout"
           >:: test_spam_a_and_timeout;
           "enter_door succeeds on first push without side-stepping"
           >:: test_enter_door_first_push;
           "enter_door side-steps on retry and returns door_failed when blocked"
           >:: test_enter_door_side_step_and_fail;
           "mash_until_overworld with race stops immediately on overworld"
           >:: test_mash_race_stops_on_overworld;
           "mash_until_overworld with race skips when already in overworld"
           >:: test_mash_race_skips_when_already_overworld;
           "mash_until_overworld with race returns overworld_failed on timeout"
           >:: test_mash_race_timeout;
         ])
