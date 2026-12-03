(* Unit tests for Sv_autostory.Enter_save: verifying boot wait, A pulses until
   the overworld minimap appears, and timeout when the save never loads.

   The fake [game_steps] below stands in for the live Switch session:
   - [sleep_ms] advances the simulated clock instead of waiting on the daemon;
   - [press_a] counts title-screen A taps instead of sending controller input;
   - [overworld_shown] returns true once the clock reaches [overworld_at],
     standing in for the overworld Poké Ball probe;
   - [now_ms] reads the simulated clock instead of the daemon timestamp. *)

open OUnit2
open Matchers
module E = Sv_autostory.Enter_save

let run_with ~overworld_at =
  let clock = ref 0 in
  let presses = ref 0 in
  let sleeps = ref [] in
  (* In-memory stand-in for live Switch waits, A presses, overworld probe,
     and daemon clock. *)
  let fake_game_steps : E.game_steps =
    {
      sleep_ms =
        (fun ms ->
          sleeps := ms :: !sleeps;
          clock := !clock + ms);
      press_a = (fun () -> incr presses);
      overworld_shown = (fun () -> !clock >= overworld_at);
      now_ms = (fun () -> !clock);
    }
  in
  let result = E.run ~log:ignore fake_game_steps in
  (result, !presses, List.rev !sleeps)

let test_immediate_overworld _ =
  let result, presses, sleeps = run_with ~overworld_at:E.boot_wait_ms in
  assert_that (result = Ok ()) (equal_to true);
  assert_that presses (equal_to ~printer:string_of_int 0);
  assert_that sleeps (equal_to [ E.boot_wait_ms ])

let test_pulses_until_loaded _ =
  let target = E.boot_wait_ms + (3 * E.poll_wait_ms) in
  let result, presses, _ = run_with ~overworld_at:target in
  assert_that (result = Ok ()) (equal_to true);
  assert_that presses (equal_to ~printer:string_of_int 3)

let test_timeout _ =
  let result, presses, _ = run_with ~overworld_at:(E.timeout_ms + 10_000) in
  assert_that
    (match result with
    | Error s -> String.starts_with ~prefix:"SV enter_save:" s
    | Ok () -> false)
    (equal_to true);
  assert_that (presses > 0) (equal_to true)

let () =
  run_test_tt_main
    ("enter_save"
    >::: [
           "immediate overworld after boot" >:: test_immediate_overworld;
           "pulses A until overworld loads" >:: test_pulses_until_loaded;
           "times out if overworld never appears" >:: test_timeout;
         ])
