(* Scarce_gate.decide: which runs ask the scarce-run gate and for which
   console, from the run's flags, consoles.json, the terminal and the
   environment (no file, process or console touched). *)

open OUnit2
open Matchers
open Scarce_gate

let console_a : Console_config.console =
  {
    id = "console-a";
    name = "Console A";
    backend =
      Switch
        { serial = Some "/dev/serial-a"; capture = "0"; capture_fourcc = None };
    watch_port = None;
  }

let console_b : Console_config.console =
  {
    id = "console-b";
    name = "Console B";
    backend =
      Switch
        { serial = Some "/dev/serial-b"; capture = "1"; capture_fourcc = None };
    watch_port = None;
  }

let emulator : Console_config.console =
  {
    id = "mgba";
    name = "Local mGBA";
    backend = Mgba { port = Console_config.default_mgba_port };
    watch_port = None;
  }

let env pairs key = List.assoc_opt key pairs

(* An agent's shell: no terminal, no SCARCE_RUN_HUMAN. *)
let agent ?(env_pairs = []) consoles =
  { consoles; stdin_is_terminal = false; getenv = env env_pairs }

let all = [ emulator; console_a; console_b ]
let decides ?implicit_console ctx flags = decide ?implicit_console ctx flags
let program flags = "frlg.mail_glitch" :: flags

let test_emulator_runs_are_not_asked _ =
  List.iter
    (fun flags ->
      assert_that
        (decides (agent all) (program flags))
        (is_ok_and_holds (equal_to Not_a_console_run)))
    [
      [];
      [ "--console"; "mgba" ];
      [ "--console"; "MGBA" ];
      [ "--backend"; "mgba"; "--mgba-port"; "47810" ];
      [ "--consoles"; "mgba" ];
    ]

let test_replay_is_not_asked _ =
  assert_that
    (decides (agent all)
       (program [ "--backend"; "switch"; "--replay"; "run.mp4" ]))
    (is_ok_and_holds (equal_to Not_a_console_run))

let test_console_flag_asks_its_id _ =
  List.iter
    (fun name ->
      assert_that
        (decides (agent all) (program [ "--console"; name ]))
        (is_ok_and_holds (equal_to (Ask "console-a"))))
    [ "console-a"; "a"; "A"; "Console A"; "console a" ]

let test_console_flag_without_consoles_json _ =
  assert_that
    (decides (agent []) (program [ "--console"; "B" ]))
    (is_ok_and_holds (equal_to (Ask "console-b")));
  assert_that
    (decides (agent []) (program [ "--console"; "mgba-2" ]))
    (is_ok_and_holds (equal_to Not_a_console_run))

let test_backend_switch_asks_by_devices _ =
  let devices serial capture =
    [ "--backend"; "switch"; "--serial"; serial; "--capture"; capture ]
  in
  assert_that
    (decides (agent all) (program (devices "/dev/serial-b" "1")))
    (is_ok_and_holds (equal_to (Ask "console-b")));
  assert_that
    (decides (agent all) (program (devices "/dev/other" "1")))
    (is_error_and_holds (contains_substring "--console ID"));
  assert_that
    (decides (agent [ emulator; console_a ]) (program [ "--backend=switch" ]))
    (is_ok_and_holds (equal_to (Ask "console-a")));
  assert_that
    (decides (agent all) (program [ "--backend"; "switch" ]))
    (is_error_and_holds (contains_substring "--console ID"))

let test_serial_or_capture_alone_is_a_console_run _ =
  List.iter
    (fun flags ->
      assert_that
        (decides (agent [ console_a ]) (program flags))
        (is_ok_and_holds (equal_to (Ask "console-a"))))
    [ [ "--serial"; "/dev/serial-a" ]; [ "--capture"; "0" ] ]

let test_consoles_flag _ =
  assert_that
    (decides (agent all) (program [ "--consoles"; "mgba,b" ]))
    (is_ok_and_holds (equal_to (Ask "console-b")));
  List.iter
    (fun names ->
      assert_that
        (decides (agent all) (program [ "--consoles"; names ]))
        (is_ok_and_holds (equal_to (Ask "console-a,console-b"))))
    [ "a,b"; "console-b,console-a"; "b,a,b"; "a,mgba,b" ]

let test_only_console_is_a_console_run _ =
  assert_that
    (decides (agent [ console_a ]) (program []))
    (is_ok_and_holds (equal_to (Ask "console-a")));
  assert_that
    (decides
       (agent
          ~env_pairs:[ (Console_config.console_id_env, "console-a") ]
          [ console_a ])
       (program []))
    (is_ok_and_holds (equal_to Not_a_console_run));
  assert_that
    (decides (agent [ emulator ]) (program []))
    (is_ok_and_holds (equal_to Not_a_console_run))

let test_single_plan_asks_only_for_a_named_console _ =
  let plan flags = [ "--plan"; "cp-01.plan.json" ] @ flags in
  assert_that
    (decides ~implicit_console:false (agent [ console_a ]) (plan []))
    (is_ok_and_holds (equal_to Not_a_console_run));
  assert_that
    (decides ~implicit_console:false (agent all) (plan [ "--console"; "b" ]))
    (is_ok_and_holds (equal_to (Ask "console-b")))

let test_human_by_env _ =
  let ctx = agent ~env_pairs:[ (human_env, "1") ] all in
  assert_that
    (decides ctx (program [ "--console"; "a" ]))
    (is_ok_and_holds (equal_to Human));
  assert_that
    (decides ctx (program [ "--backend"; "switch" ]))
    (is_ok_and_holds (equal_to Human));
  assert_that
    (decides
       (agent ~env_pairs:[ (human_env, "0") ] all)
       (program [ "--console"; "a" ]))
    (is_ok_and_holds (equal_to (Ask "console-a")))

let test_human_by_terminal _ =
  let ctx = { (agent all) with stdin_is_terminal = true } in
  assert_that
    (decides ctx (program [ "--console"; "a" ]))
    (is_ok_and_holds (equal_to Human));
  assert_that
    (decides ctx (program [ "--console"; "mgba" ]))
    (is_ok_and_holds (equal_to Not_a_console_run))

(* The decision does not read SCARCE_RUN_ID: an agent's run asks with or
   without it, and the gate's verify answers. *)
let test_agent_asks_with_or_without_launch_id _ =
  List.iter
    (fun env_pairs ->
      assert_that
        (decides (agent ~env_pairs all) (program [ "--console"; "b" ]))
        (is_ok_and_holds (equal_to (Ask "console-b"))))
    [ []; [ ("SCARCE_RUN_ID", "20261220-000000-1") ] ]

let test_last_console_flag_wins _ =
  assert_that
    (decides (agent all) (program [ "--console"; "a"; "--console"; "b" ]))
    (is_ok_and_holds (equal_to (Ask "console-b")))

let () =
  run_test_tt_main
    ("scarce_gate"
    >::: [
           "emulator runs are not asked" >:: test_emulator_runs_are_not_asked;
           "replay is not asked" >:: test_replay_is_not_asked;
           "--console asks its id" >:: test_console_flag_asks_its_id;
           "--console without consoles.json"
           >:: test_console_flag_without_consoles_json;
           "--backend switch asks by devices"
           >:: test_backend_switch_asks_by_devices;
           "--serial or --capture alone"
           >:: test_serial_or_capture_alone_is_a_console_run;
           "--consoles" >:: test_consoles_flag;
           "the only console" >:: test_only_console_is_a_console_run;
           "--plan" >:: test_single_plan_asks_only_for_a_named_console;
           "human by env" >:: test_human_by_env;
           "human by terminal" >:: test_human_by_terminal;
           "agent with or without a launch id"
           >:: test_agent_asks_with_or_without_launch_id;
           "last --console wins" >:: test_last_console_flag_wins;
         ])
