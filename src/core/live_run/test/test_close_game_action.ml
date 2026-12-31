(* Typed tests for Series_daemons.close_game_action: --close-game runs only
   after a passing Switch series so failed runs preserve console state. *)

open OUnit2
open Matchers

let switch_backend =
  Daemon_process.Switch
    {
      serial = Some "/dev/ttyUSB0";
      frames = Capture { device = "/dev/video0"; fourcc = None };
    }

let mgba_backend = Daemon_process.Mgba { port = 47810 }

(* Re-declared so [ppx_deriving] derives [show_close_game_action], the
   printer for a mismatch. *)
type close_game_action = Series_daemons.close_game_action =
  | Close_game
  | Skip_failed_run
  | No_close
[@@deriving show]

let case name ~close_game ~backend ~passed ~expected =
  name >:: fun _ ->
  assert_that
    (Series_daemons.close_game_action ~close_game ~backend ~passed)
    (equal_to ~printer:show_close_game_action ~msg:name expected)

let () =
  run_test_tt_main
    ("close_game_action"
    >::: [
           case "switch pass with --close-game closes" ~close_game:true
             ~backend:switch_backend ~passed:true
             ~expected:Series_daemons.Close_game;
           case "switch fail with --close-game skips to preserve console state"
             ~close_game:true ~backend:switch_backend ~passed:false
             ~expected:Series_daemons.Skip_failed_run;
           case "switch pass without --close-game is no-op" ~close_game:false
             ~backend:switch_backend ~passed:true
             ~expected:Series_daemons.No_close;
           case "switch fail without --close-game is no-op" ~close_game:false
             ~backend:switch_backend ~passed:false
             ~expected:Series_daemons.No_close;
           case "mgba pass with --close-game is no-op" ~close_game:true
             ~backend:mgba_backend ~passed:true
             ~expected:Series_daemons.No_close;
           case "mgba fail with --close-game is no-op" ~close_game:true
             ~backend:mgba_backend ~passed:false
             ~expected:Series_daemons.No_close;
         ])
