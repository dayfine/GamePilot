(* Multi_console_flags: parsing --consoles, --mgba-ports, repeatable
   --slot-options, and validation against Descriptor.console_spec. *)

open OUnit2
open Matchers
module F = Run_args.Multi_console_flags

let test_parse_consoles_and_slot_options _ =
  let args =
    [
      "--consoles";
      "switch-1,switch-2";
      "--options";
      "count=5";
      "--slot-options";
      "host:catch=false";
      "--slot-options";
      "1:catch=true,ball=premier";
      "--slot-options";
      "1:tera=true";
    ]
  in
  match F.parse args with
  | Error e -> assert_failure e
  | Ok (parsed, remaining) ->
      assert_that parsed.selection
        (equal_to (F.Consoles [ "switch-1"; "switch-2" ]));
      assert_that parsed.slot_options
        (equal_to
           [
             ("host", [ ("catch", "false") ]);
             ("1", [ ("catch", "true"); ("ball", "premier"); ("tera", "true") ]);
           ]);
      assert_that remaining (equal_to [ "--options"; "count=5" ])

let test_parse_mgba_ports _ =
  match F.parse [ "--mgba-ports"; "47810,47811"; "--mode"; "testing" ] with
  | Error e -> assert_failure e
  | Ok (parsed, remaining) ->
      assert_that parsed.selection (equal_to (F.Mgba_ports [ 47810; 47811 ]));
      assert_that remaining (equal_to [ "--mode"; "testing" ])

let test_parse_rejects_errors _ =
  assert_that
    (F.parse [ "--consoles"; "a,a" ])
    (is_error_and_holds (contains_substring "duplicate"));
  assert_that
    (F.parse [ "--consoles"; "a,b"; "--mgba-ports"; "47810,47811" ])
    (is_error_and_holds (contains_substring "cannot be combined"));
  assert_that
    (F.parse [ "--mgba-ports"; "47810,0" ])
    (is_error_and_holds (contains_substring "invalid port"));
  assert_that
    (F.parse [ "--mgba-ports"; "47810,47810" ])
    (is_error_and_holds (contains_substring "duplicate"));
  assert_that
    (F.parse [ "--slot-options"; "badformat" ])
    (is_error_and_holds (contains_substring "<slot>:<k=v,...>"));
  assert_that (F.parse [ "--consoles" ])
    (is_error_and_holds (contains_substring "needs a value"))

let test_validate_single_spec _ =
  assert_that
    (F.validate ~program:"frlg.mail_glitch" Single F.empty)
    (is_ok_and_holds (equal_to ()));
  let with_consoles = { F.empty with selection = Consoles [ "a"; "b" ] } in
  assert_that
    (F.validate ~program:"frlg.mail_glitch" Single with_consoles)
    (is_error_and_holds (contains_substring "single-console"));
  let with_slot_opts =
    { F.empty with slot_options = [ ("0", [ ("k", "v") ]) ] }
  in
  assert_that
    (F.validate ~program:"frlg.mail_glitch" Single with_slot_opts)
    (is_error_and_holds (contains_substring "single-console"))

let test_validate_multi_spec _ =
  let spec : Program_registry.console_spec =
    Multi { min_consoles = 2; max_consoles = 4; roles = [ "host"; "joiner" ] }
  in
  assert_that
    (F.validate ~program:"sv.tera_multi_farmer" spec F.empty)
    (is_error_and_holds (contains_substring "requires 2..4 consoles"));
  let too_few = { F.empty with selection = Consoles [ "a" ] } in
  assert_that
    (F.validate ~program:"sv.tera_multi_farmer" spec too_few)
    (is_error_and_holds (contains_substring "got 1"));
  let too_many =
    { F.empty with selection = Consoles [ "a"; "b"; "c"; "d"; "e" ] }
  in
  assert_that
    (F.validate ~program:"sv.tera_multi_farmer" spec too_many)
    (is_error_and_holds (contains_substring "got 5"));
  let valid =
    {
      F.selection = Mgba_ports [ 47810; 47811; 47812 ];
      slot_options =
        [ ("host", [ ("catch", "false") ]); ("2", [ ("ball", "premier") ]) ];
    }
  in
  assert_that
    (F.validate ~program:"sv.tera_multi_farmer" spec valid)
    (is_ok_and_holds (equal_to ()));
  let bad_slot =
    { valid with slot_options = [ ("observer", [ ("x", "1") ]) ] }
  in
  assert_that
    (F.validate ~program:"sv.tera_multi_farmer" spec bad_slot)
    (is_error_and_holds (contains_substring "unknown --slot-options slot"))

let test_registry_console_specs _ =
  let multi_ids =
    Program_registry.all
    |> List.filter (fun (p : Program_registry.t) -> p.consoles <> Single)
    |> List.map (fun (p : Program_registry.t) -> p.id)
  in
  assert_that multi_ids (equal_to [ "frlg.link_trade"; "sv.tera_multi_farmer" ]);
  assert_that
    (Option.map
       (fun (p : Program_registry.t) -> p.consoles)
       (Program_registry.find "sv.tera_multi_farmer"))
    (is_some_and
       (equal_to
          (Program_registry.Multi
             {
               min_consoles = 2;
               max_consoles = 4;
               roles = [ "host"; "joiner_1"; "joiner_2"; "joiner_3" ];
             })))

let () =
  run_test_tt_main
    ("multi_console_flags"
    >::: [
           "parses --consoles and repeatable --slot-options"
           >:: test_parse_consoles_and_slot_options;
           "parses --mgba-ports" >:: test_parse_mgba_ports;
           "rejects malformed or conflicting flags"
           >:: test_parse_rejects_errors;
           "validates against Single console_spec" >:: test_validate_single_spec;
           "validates against Multi console_spec" >:: test_validate_multi_spec;
           "registry console_spec matches registered multi-console programs"
           >:: test_registry_console_specs;
         ])
