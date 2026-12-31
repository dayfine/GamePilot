(* Plan_command: flag parsing delegated to Pokemon_flags, party size validation
   in parse and options, backend frame-model and Switch RNG reset mode
   selection, log file open/close lifecycle, and replay flag parity. No fakes:
   log tests write to an OUnit2 temporary folder. *)

open OUnit2
open Matchers
open Frlg_series

type flags = Plan_command.flags = {
  state : string option;
  port : int;
  log_file : string option;
  party : string;
  center : string option;
  walk : bool;
  end_check_only : bool;
  grind_cap : int option;
}
[@@deriving test_matcher, show]

type box = Wire.box = { x : float; y : float; w : float; h : float }
[@@deriving show]

type tile_color = Switch.Home_screen.tile_color = {
  min : int * int * int;
  max : int * int * int;
}
[@@deriving show]

type rng_reset_mode = Frlg_actions.Rng_reset.mode =
  | Mgba
  | Switch of { picture : box; tile : tile_color }
[@@deriving show]

let text = equal_to ~printer:Fun.id
let flag = equal_to ~printer:string_of_bool
let count = equal_to ~printer:string_of_int
let reset_mode = equal_to ~printer:show_rng_reset_mode
let parse args = Plan_command.parse Plan_command.defaults args

let backend kind viewport : Wire.backend =
  {
    kind;
    game_code = "";
    frame_rate = 60.;
    width = 1920;
    height = 1080;
    viewport;
    game_width = 240;
    game_height = 160;
  }

let test_parse_all_flags _ =
  let args =
    [
      "--state";
      "start.ss";
      "--port";
      "47901";
      "--log";
      "story.log";
      "--party";
      "blastoise,pidgey,abra";
      "--center";
      "celadon";
      "--walk";
      "--end-check-only";
      "--grind-battles";
      "7";
    ]
  in
  assert_that (parse args)
    (is_ok_and_holds
       (match_flags
          ~state:(is_some_and (text "start.ss"))
          ~port:(count 47901)
          ~log_file:(is_some_and (text "story.log"))
          ~party:(text "blastoise,pidgey,abra")
          ~center:(is_some_and (text "celadon"))
          ~walk:(flag true) ~end_check_only:(flag true)
          ~grind_cap:(is_some_and (count 7))))

let test_parse_errors _ =
  assert_that
    (parse [ "--port"; "nope" ])
    (is_error_and_holds (text "bad --port nope"));
  assert_that
    (parse [ "--grind-battles"; "0" ])
    (is_error_and_holds (text "bad --grind-battles 0"));
  assert_that
    (parse [ "--grind-battles"; "many" ])
    (is_error_and_holds (text "bad --grind-battles many"));
  assert_that
    (parse [ "--make-room"; "celadon" ])
    (is_error_and_holds (text "unknown argument --make-room"));
  assert_that
    (parse [ "--full-party-read" ])
    (is_error_and_holds (text "unknown argument --full-party-read"));
  assert_that (parse [ "--state" ])
    (is_error_and_holds (text "unknown argument --state"));
  assert_that (parse [ "--unknown" ])
    (is_error_and_holds (text "unknown argument --unknown"))

let test_party_validation _ =
  let six = "a,b,c,d,e,f" in
  let seven = "a,b,c,d,e,f,g" in
  assert_that
    (parse [ "--party"; six ])
    (is_ok_and_holds (field (fun f -> f.party) (text six)));
  assert_that
    (parse [ "--party"; seven ])
    (is_error_and_holds (text ("bad --party " ^ seven ^ ": at most 6 members")));
  assert_that
    (Plan_command.options { Plan_command.defaults with party = seven })
    (is_error_and_holds (text ("bad --party " ^ seven ^ ": at most 6 members")));
  assert_that
    (Plan_command.options { Plan_command.defaults with party = " , " })
    (is_ok_and_holds
       (field
          (fun (o : Frlg_checkpoints.Checkpoint_run.options) -> o.party)
          is_none));
  let roster_of (o : Frlg_checkpoints.Checkpoint_run.options) =
    Option.map Frlg_actions.Party_roster.to_list o.party
  in
  assert_that
    (Plan_command.options { Plan_command.defaults with party = "pidgey, abra" })
    (is_ok_and_holds
       (field roster_of
          (is_some_and (elements_are [ text "pidgey"; text "abra" ]))))

let test_with_backend_frame_model _ =
  let base = Result.get_ok (Plan_command.options Plan_command.defaults) in
  let picture : Wire.box = { x = 0.1; y = 0.05; w = 0.8; h = 0.9 } in
  let no_tile : tile_color = { min = (0, 0, 0); max = (0, 0, 0) } in
  let unchanged = Plan_command.with_backend_frame_model base None in
  assert_that unchanged.default_frame_model (text "mgba");
  assert_that unchanged.rng_reset_mode (reset_mode Mgba);
  let on_switch =
    Plan_command.with_backend_frame_model base (Some (backend "switch" picture))
  in
  assert_that on_switch.default_frame_model (text "switch");
  assert_that on_switch.rng_reset_mode
    (reset_mode (Switch { picture; tile = no_tile }));
  let on_mgba =
    Plan_command.with_backend_frame_model on_switch
      (Some (backend "mgba" picture))
  in
  assert_that on_mgba.default_frame_model (text "mgba");
  assert_that on_mgba.rng_reset_mode (reset_mode Mgba);
  let on_view =
    Plan_command.with_backend_frame_model on_switch
      (Some (backend "view" picture))
  in
  assert_that on_view.default_frame_model (text "mgba");
  assert_that on_view.rng_reset_mode (reset_mode Mgba)

let test_with_logger_none _ =
  assert_that
    (Plan_command.with_logger None (fun _ -> 7))
    (is_ok_and_holds (count 7))

let test_with_logger_writes_and_closes ctx =
  let dir = bracket_tmpdir ctx in
  let path = Filename.concat dir "story.log" in
  let escaped = ref None in
  let res =
    Plan_command.with_logger (Some path) (fun log ->
        escaped := Some log;
        log "first line";
        log "second line";
        42)
  in
  assert_that res (is_ok_and_holds (count 42));
  assert_that
    (Repo_io.File_io.read path)
    (is_ok_and_holds (text "first line\nsecond line\n"));
  let log = Option.get !escaped in
  assert_that
    (Repo_io.File_io.result (fun () -> log "after close"))
    (is_error_and_holds __)

let test_with_logger_closes_on_exception ctx =
  let dir = bracket_tmpdir ctx in
  let path = Filename.concat dir "abort.log" in
  let exception Boom in
  let escaped = ref None in
  let raised =
    try
      ignore
        (Plan_command.with_logger (Some path) (fun log ->
             escaped := Some log;
             log "before boom";
             raise Boom));
      false
    with Boom -> true
  in
  assert_that raised (flag true);
  assert_that
    (Repo_io.File_io.read path)
    (is_ok_and_holds (text "before boom\n"));
  let log = Option.get !escaped in
  assert_that
    (Repo_io.File_io.result (fun () -> log "after boom"))
    (is_error_and_holds __)

let test_with_logger_open_error ctx =
  let dir = bracket_tmpdir ctx in
  let bad_path = Filename.concat dir "missing/nested/story.log" in
  let ran = ref false in
  assert_that
    (Plan_command.with_logger (Some bad_path) (fun _ -> ran := true))
    (is_error_and_holds __);
  assert_that !ran (flag false)

let test_replay_runs_dir_flag ctx =
  let dir = bracket_tmpdir ctx in
  let missing_wirelog = Filename.concat dir "absent.wire.jsonl" in
  assert_that
    (Plan_command.replay missing_wirelog "unused.plan.json"
       [ "--runs-dir"; dir; "--walk" ])
    (is_error_and_holds (contains_substring "absent.wire.jsonl"));
  assert_that
    (Plan_command.replay missing_wirelog "unused.plan.json" [ "--runs-dir" ])
    (is_error_and_holds (text "--runs-dir needs a folder"))

let () =
  run_test_tt_main
    ("plan_command"
    >::: [
           "parse accepts all single-plan flags" >:: test_parse_all_flags;
           "parse rejects bad values and series-only flags"
           >:: test_parse_errors;
           "party size validated in parse and options" >:: test_party_validation;
           "with_backend_frame_model sets Switch rng_reset_mode"
           >:: test_with_backend_frame_model;
           "with_logger None runs without a file" >:: test_with_logger_none;
           "with_logger writes and closes on return"
           >:: test_with_logger_writes_and_closes;
           "with_logger closes on exception"
           >:: test_with_logger_closes_on_exception;
           "with_logger returns Error when open fails"
           >:: test_with_logger_open_error;
           "replay accepts --runs-dir matching usage"
           >:: test_replay_runs_dir_flag;
         ])
