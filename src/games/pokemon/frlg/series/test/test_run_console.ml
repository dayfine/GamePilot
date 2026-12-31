(* Run_command.console_id: which configured console a gamepilot run drives,
   the key of its Switch RNG calibration, from the run's own flags as
   gamepilot run gives them to the series (--console expanded through
   consoles.json, or --serial and --capture), on the repo's own FRLG plans.
   No fakes: consoles.json is a real file under a temporary folder, and no
   GAMEPILOT_CONSOLE_ID is read. *)

open OUnit2
open Matchers
open Frlg_series

let programs = "src/games/pokemon/frlg/programs"

let plan_dir program =
  Result.get_ok
    (Repo_io.Repo_files.require (Filename.concat programs (program ^ "/plans")))

let switch_console id serial capture : Console_config.console =
  {
    id;
    name = id;
    backend = Switch { serial = Some serial; capture; capture_fourcc = None };
    watch_port = None;
  }

let consoles =
  [
    switch_console "console-a" "/dev/cu.board-a" "0";
    switch_console "console-b" "/dev/cu.board-b" "1";
  ]

let consoles_file () =
  let dir = Filename.temp_file "run_console_" "" in
  Sys.remove dir;
  let path = Filename.concat dir "consoles.json" in
  Result.get_ok (Console_config.save ~path consoles);
  path

(* The wild RNG program runs one (02-shiny-ekans); mail_glitch's
   first checkpoints, up to 02-trade-farfetchd, run none. *)
let rng_range = ("rng/wild", "01-route10-grass", "02-shiny-ekans")

let plain_range =
  ("glitch/mail_glitch", "01-celadon-setup", "02-trade-farfetchd")

(* The flags as gamepilot run hands them on (--console expanded), their
   backend, and the console the series from [from_id] to [to_id] drives. *)
let run_console (program, from_id, to_id) args =
  let path = consoles_file () in
  let ( let* ) = Result.bind in
  let* flags =
    Console_config.expand_console_flag ~path ~env_console_id:None
      ([ "--from"; from_id; "--to"; to_id; "--mode"; "testing" ] @ args)
  in
  let* f = Pokemon_flags.parse Pokemon_flags.defaults flags in
  let* backend =
    Run_flags.daemon_backend f Engine_run.Checkpoint_trials.Testing
  in
  Run_command.console_id ~consoles ~plan_dir:(plan_dir program) ~from_id ~to_id
    backend

(* The options read before any button, on the Unown hunt's own plan. *)
let check_letter ?log ?(id = "100-unown") options =
  let options =
    List.fold_left
      (fun o (k, v) -> Run_options.set o k v)
      Run_options.none options
  in
  Run_command.check_letter ?log ~options
    ~plan_dir:(plan_dir "dex/collection")
    ~from_id:id ~to_id:id ()

let console_is id = is_ok_and_holds (is_some_and (equal_to ~printer:Fun.id id))
let board name = [ "--backend"; "switch"; "--serial"; name; "--capture"; "1" ]

let () =
  run_test_tt_main
    ("run_console"
    >::: [
           ( "--console names the console" >:: fun _ ->
             assert_that
               (run_console rng_range [ "--console"; "console-b" ])
               (console_is "console-b") );
           ( "--serial and --capture of a configured console" >:: fun _ ->
             assert_that
               (run_console rng_range (board "/dev/cu.board-b"))
               (console_is "console-b") );
           ( "an unconfigured board with an RNG checkpoint is refused"
           >:: fun _ ->
             assert_that
               (run_console rng_range (board "/dev/cu.board-z"))
               (is_error_and_holds
                  (equal_to ~printer:Fun.id
                     Frlg_actions.Checkpoint_rng_actions.no_console)) );
           ( "an unconfigured board with no RNG checkpoint runs" >:: fun _ ->
             assert_that
               (run_console plain_range (board "/dev/cu.board-z"))
               (is_ok_and_holds is_none) );
           ( "a letter of the Unown's chamber runs, another is refused"
           >:: fun _ ->
             assert_that (check_letter []) (is_ok_and_holds (equal_to ()));
             assert_that
               (check_letter [ ("letter", "?") ])
               (is_ok_and_holds (equal_to ()));
             assert_that
               (check_letter [ ("letter", "c") ])
               (is_error_and_holds
                  (equal_to ~printer:Fun.id
                     "--options letter=c: tanoby_ruins_monean_chamber has no \
                      Unown C, only A, ?")) );
           ( "a letter with no Unown hunt in the range is logged" >:: fun _ ->
             let logs = ref [] in
             assert_that
               (check_letter
                  ~log:(fun line -> logs := line :: !logs)
                  ~id:"02-voltorb"
                  [ ("letter", "c") ])
               (is_ok_and_holds (equal_to ()));
             assert_that !logs
               (elements_are
                  [
                    equal_to ~printer:Fun.id
                      "--options letter=c: no Unown hunt in this range, so it \
                       does nothing.";
                  ]) );
           ( "a letter needs the RNG hunt" >:: fun _ ->
             assert_that
               (check_letter [ ("letter", "a"); ("shiny", "false") ])
               (is_error_and_holds
                  (equal_to ~printer:Fun.id
                     "--options letter needs the RNG hunt: drop shiny=false"))
           );
           ( "mGBA has no Switch calibration" >:: fun _ ->
             assert_that (run_console rng_range []) (is_ok_and_holds is_none) );
         ])
