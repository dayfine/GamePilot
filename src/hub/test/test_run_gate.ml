(* Run_gate and Person_token: who starts a run through the hub (the page's
   person token, a gate launch named in a header, or neither), what the run
   is given, and the hub's own question to the scarce-run gate, with a fake
   gate (the real script is never run here). The router's routes that start a
   run answer 403 with the gate's reason, before anything is spawned. *)

open OUnit2
open Matchers
open Ui_hub

let token = "0123456789abcdef0123456789abcdef"
let refusal = "scarce-run: refused [verify] no launch. Fix: start it through it"

let switch_console : Console_config.console =
  {
    id = "console-t";
    name = "Test Switch";
    backend =
      Switch
        {
          serial = Some "/dev/cu.fake-gate-test";
          capture = "97";
          capture_fourcc = None;
        };
    watch_port = None;
  }

let emulator : Console_config.console =
  {
    id = "mgba";
    name = "Local mGBA";
    backend = Mgba { port = Console_config.default_mgba_port };
    watch_port = None;
  }

let consoles = [ switch_console; emulator ]

type asked = { env : string array; command : string; resource : string }

(* A gate with [token] whose question answers [answer] and is recorded, and
   whose log lines are kept. *)
let fake_gate answer =
  let asked = ref [] and logged = ref [] in
  let ask ~env ~command resource =
    asked := { env; command; resource } :: !asked;
    answer
  in
  let gate =
    Run_gate.create ~ask
      ~log:(fun l -> logged := l :: !logged)
      (Person_token.of_string token)
  in
  (gate, asked, logged)

let headers pairs name = List.assoc_opt name pairs
let starter gate pairs = Run_gate.starter gate ~header:(headers pairs)
let person = [ (Person_token.header, token) ]
let launch id = [ (Run_gate.launch_header, id) ]

let switch_run =
  [
    "gamepilot";
    "run";
    "frlg.supplies";
    "--backend";
    "switch";
    "--capture";
    "97";
    "--serial";
    "/dev/cu.fake-gate-test";
  ]

let emulator_run =
  [
    "gamepilot";
    "run";
    "frlg.supplies";
    "--backend";
    "mgba";
    "--mgba-port";
    "47810";
  ]

let admit ?(run = switch_run) answer pairs =
  let gate, asked, logged = fake_gate answer in
  let result = Run_gate.admit gate (starter gate pairs) consoles run in
  (result, !asked, !logged)

let has_entry entry env = Array.exists (String.equal entry) env

let is_forbidden_with parts =
  is_error_and_holds
    (pair (equal_to 403)
       (all_of (List.map (fun p -> contains_substring p) parts)))

let test_token_is_random_hex _ =
  let a = Person_token.create () and b = Person_token.create () in
  let page t = Person_token.embed t Person_token.placeholder in
  assert_that (String.length (page a)) (equal_to 32);
  assert_that
    (String.for_all
       (function '0' .. '9' | 'a' .. 'f' -> true | _ -> false)
       (page a))
    (equal_to true);
  assert_that (page a = page b) (equal_to false)

let test_token_matches_only_itself _ =
  let t = Person_token.of_string token in
  assert_that
    ( Person_token.matches t token,
      Person_token.matches t "",
      Person_token.matches t (token ^ "0"),
      Person_token.matches (Person_token.of_string "") "" )
    (equal_to (true, false, false, false))

let test_page_gets_the_token _ =
  let page =
    {|<meta name="gamepilot-person" content="__GAMEPILOT_PERSON__">|}
  in
  assert_that
    (Person_token.embed (Person_token.of_string token) page)
    (equal_to ({|<meta name="gamepilot-person" content="|} ^ token ^ {|">|}))

let test_starter_from_headers _ =
  let gate, _, _ = fake_gate Scarce_verify.Allowed in
  assert_that
    [
      starter gate person;
      starter gate (person @ launch "L1");
      starter gate (launch "L1");
      starter gate (launch "  ");
      starter gate [ (Person_token.header, "stale") ];
      starter gate [];
    ]
    (equal_to
       Run_gate.
         [
           Person;
           Person;
           Agent { launch = Some "L1"; stale_token = false };
           Agent { launch = None; stale_token = false };
           Agent { launch = None; stale_token = true };
           Agent { launch = None; stale_token = false };
         ])

let test_person_run_is_marked_and_not_asked _ =
  let result, asked, _ = admit (Scarce_verify.Refused refusal) person in
  assert_that
    (result, List.length asked)
    (equal_to (Ok [ "SCARCE_RUN_HUMAN=1" ], 0))

let test_launch_run_is_asked_with_its_id _ =
  let result, asked, _ = admit Scarce_verify.Allowed (launch "L1") in
  assert_that result (is_ok_and_holds (equal_to [ "SCARCE_RUN_ID=L1" ]));
  match asked with
  | [ a ] ->
      assert_that
        ( a.resource,
          a.command,
          has_entry "SCARCE_RUN_ID=L1" a.env,
          Array.exists (String.starts_with ~prefix:"SCARCE_RUN_HUMAN=") a.env )
        (equal_to ("console-t", "gamepilot ui", true, false))
  | _ -> assert_failure "expected one question to the gate"

let test_refused_launch_is_403_with_the_reason _ =
  let result, _, _ = admit (Scarce_verify.Refused refusal) (launch "L1") in
  assert_that result (is_forbidden_with [ refusal; Run_gate.launch_header ])

let test_unmarked_run_is_asked_with_no_id _ =
  let result, asked, _ = admit (Scarce_verify.Refused refusal) [] in
  assert_that result (is_forbidden_with [ refusal ]);
  assert_that
    (List.map
       (fun a -> Array.exists (String.starts_with ~prefix:"SCARCE_RUN_") a.env)
       asked)
    (equal_to [ false ])

let test_stale_token_says_reload _ =
  let result, _, _ =
    admit (Scarce_verify.Refused refusal) [ (Person_token.header, "stale") ]
  in
  assert_that result (is_forbidden_with [ "reload the page"; refusal ])

let test_emulator_run_is_never_asked _ =
  let result, asked, _ =
    admit ~run:emulator_run (Scarce_verify.Refused refusal) []
  in
  assert_that (result, List.length asked) (equal_to (Ok [], 0))

let test_unasked_gate_lets_the_run_go_and_logs_once _ =
  let result, _, logged =
    admit (Scarce_verify.Unasked "no sh") [ (Person_token.header, "stale") ]
  in
  assert_that (result, List.length logged) (equal_to (Ok [], 1));
  assert_that
    (List.exists (fun l -> Strings.Contains.substring l token) logged)
    (equal_to false)

let test_sequence_run_asks_its_console _ =
  let run = [ "gamepilot"; "run"; "seq.json"; "--console"; "console-t" ] in
  let _, asked, _ = admit ~run Scarce_verify.Allowed [] in
  assert_that (List.map (fun a -> a.resource) asked) (equal_to [ "console-t" ])

(* The hub's own marks, from where it was started, are not a run's (the
   environment itself is not changed here: OUnit checks it is not). *)
let test_hub_marks_are_not_passed_on _ =
  assert_that
    (Run_gate.without_marks
       [|
         "SCARCE_RUN_HUMAN=1";
         "PATH=/bin";
         "SCARCE_RUN_ID=hub-launch";
         "SCARCE_RUN_HUMANS=kept";
       |])
    (equal_to [| "PATH=/bin"; "SCARCE_RUN_HUMANS=kept" |])

(* The router over a temp runs folder with the test Switch configured. *)
let with_hub body =
  let dir = Filename.temp_file "hub_gate_" "" in
  Sys.remove dir;
  Unix.mkdir dir 0o755;
  let config_path = Filename.concat dir "consoles.json" in
  (match Console_config.save ~path:config_path consoles with
  | Ok () -> ()
  | Error e -> assert_failure e);
  let mgr = Run_manager.create ~config_path ~runs_dir:dir () in
  let gate, asked, _ = fake_gate (Scarce_verify.Refused refusal) in
  let route ?(pairs = []) meth path body =
    Http_router.route ~gate ~header:(headers pairs) mgr meth path body
  in
  let result = body route asked in
  Sys.remove config_path;
  Sys.rmdir dir;
  result

let run_request =
  {|{"console":"console-t","program":"frlg.supplies","from":"01-mail-and-repels","to":"01-mail-and-repels"}|}

let sequence_request =
  {|{"console":"console-t","file":"src/games/pokemon/plza/sequences/language-sweep.sequence.json"}|}

let test_routes_refuse_an_agents_run_with_403 _ =
  with_hub (fun route asked ->
      let answers =
        [
          route "POST" "/api/runs" run_request;
          route ~pairs:(launch "L1") "POST" "/api/runs" run_request;
          route "POST" "/api/sequences" sequence_request;
        ]
      in
      assert_that
        (List.map (fun (code, _, _) -> code) answers)
        (equal_to [ 403; 403; 403 ]);
      assert_that
        (List.for_all
           (fun (_, _, body) -> Strings.Contains.substring body "no launch")
           answers)
        (equal_to true);
      assert_that (List.length !asked) (equal_to 3))

let test_page_holds_the_token_and_json_does_not _ =
  with_hub (fun route _ ->
      let _, _, page = route "GET" "/" "" in
      let bodies =
        List.map
          (fun p ->
            let _, _, b = route "GET" p "" in
            b)
          [ "/api/runs"; "/api/consoles"; "/api/history"; "/app.js" ]
      in
      assert_that
        ( Strings.Contains.substring page
            ({|name="gamepilot-person" content="|} ^ token),
          List.exists (fun b -> Strings.Contains.substring b token) bodies )
        (equal_to (true, false)))

let () =
  run_test_tt_main
    ("run_gate"
    >::: [
           "token is random hex" >:: test_token_is_random_hex;
           "token matches only itself" >:: test_token_matches_only_itself;
           "page gets the token" >:: test_page_gets_the_token;
           "starter from headers" >:: test_starter_from_headers;
           "person's run is marked, not asked"
           >:: test_person_run_is_marked_and_not_asked;
           "launch run is asked with its id"
           >:: test_launch_run_is_asked_with_its_id;
           "refused launch is 403 with the reason"
           >:: test_refused_launch_is_403_with_the_reason;
           "unmarked run is asked with no id"
           >:: test_unmarked_run_is_asked_with_no_id;
           "stale token says reload" >:: test_stale_token_says_reload;
           "emulator run is never asked" >:: test_emulator_run_is_never_asked;
           "unasked gate lets the run go, logs once"
           >:: test_unasked_gate_lets_the_run_go_and_logs_once;
           "sequence run asks its console"
           >:: test_sequence_run_asks_its_console;
           "hub's marks are not passed on" >:: test_hub_marks_are_not_passed_on;
           "routes refuse an agent's run with 403"
           >:: test_routes_refuse_an_agents_run_with_403;
           "page holds the token, JSON does not"
           >:: test_page_holds_the_token_and_json_does_not;
         ])
