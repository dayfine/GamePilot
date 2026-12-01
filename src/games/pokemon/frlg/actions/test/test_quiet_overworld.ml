(* Quiet_overworld: the quiet counted from the wait's start or the last change
   of what shows, the fork's quiet_overworld rule, and the log line. *)

open OUnit2
open Matchers
open Frlg_actions
module Q = Quiet_overworld

let box = { Q.nothing with dialog = true }
let battle = { Q.nothing with battle = true }
let black = { Q.nothing with fade = Screen_state.Fade.Black }

(* A watch started at 0 ms that saw each [(t_ms, showing)] in turn. *)
let watched frames =
  Q.judge
    (List.fold_left
       (fun w (t_ms, s) -> Q.see w ~t_ms s)
       (Q.start ~t_ms:0.) frames)

let quiet_ms ms = field (fun (s : Q.settle) -> s.quiet_ms) (float_equal ms)

let judge_cases =
  [
    ( "no frame: not seen, not quiet" >:: fun _ ->
      let s = watched [] in
      assert_that s
        (all_of
           [
             field (fun (s : Q.settle) -> s.seen) (equal_to false);
             field (fun s -> Q.quiet s ~quiet_ms:0) (equal_to false);
           ]) );
    ( "nothing from the start: quiet since the start" >:: fun _ ->
      assert_that
        (watched [ (400., Q.nothing); (1200., Q.nothing) ])
        (all_of
           [
             quiet_ms 1200.;
             field
               (fun s -> Q.quiet s ~quiet_ms:Q.after_battle_quiet_ms)
               (equal_to true);
           ]) );
    ( "a box that closed: quiet since it closed" >:: fun _ ->
      assert_that
        (watched
           [ (100., box); (500., box); (700., Q.nothing); (1500., Q.nothing) ])
        (all_of
           [
             quiet_ms 800.;
             field
               (fun s -> Q.quiet s ~quiet_ms:Q.after_battle_quiet_ms)
               (equal_to false);
           ]) );
    ( "a box still up a long time: not quiet" >:: fun _ ->
      assert_that
        (watched [ (100., box); (5000., box) ])
        (all_of
           [
             quiet_ms 4900.;
             field (fun (s : Q.settle) -> s.showing) (equal_to box);
             field (fun s -> Q.quiet s ~quiet_ms:1000) (equal_to false);
           ]) );
    ( "a battle then its black: the quiet starts at the black" >:: fun _ ->
      assert_that
        (watched [ (100., battle); (900., black); (1300., black) ])
        (all_of
           [
             quiet_ms 400.;
             field (fun (s : Q.settle) -> s.showing) (equal_to black);
           ]) );
  ]

let describe_cases =
  [
    ( "no frame seen" >:: fun _ ->
      assert_that (Q.describe (watched [])) (equal_to "no frame seen") );
    ( "nothing showing" >:: fun _ ->
      assert_that
        (Q.describe (watched [ (1000., Q.nothing) ]))
        (equal_to "nothing showing (quiet 1.0 s)") );
    ( "a box showing" >:: fun _ ->
      assert_that
        (Q.describe (watched [ (100., box); (400., box) ]))
        (equal_to "dialog box showing (quiet 0.3 s)") );
  ]

let constant_cases =
  [
    ( "the fork's AFTER_BATTLE_QUIET and BATTLE_EXIT_TIMEOUT" >:: fun _ ->
      assert_that
        (Q.after_battle_quiet_ms, Q.battle_exit_timeout_ms)
        (pair (equal_to 1000) (equal_to 10_000)) );
  ]

let () =
  run_test_tt_main
    ("quiet overworld" >::: judge_cases @ describe_cases @ constant_cases)
