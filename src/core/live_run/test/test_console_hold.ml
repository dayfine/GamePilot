(* Console_hold: which claim key a backend takes, and the claim held for the
   body's life and released after. No fakes: the claims are real files and
   locks under a temporary folder, and the consoles a literal list standing in
   for consoles.json. *)

open OUnit2
open Matchers
module Claim = Console_claim.Claim
module R = Console_claim.Claim_record

let console_a : Console_config.console =
  {
    id = "console-a";
    name = "Console A";
    backend =
      Switch
        {
          serial = Some "/dev/cu.board-a";
          capture = "0";
          capture_fourcc = None;
        };
    watch_port = None;
  }

let mgba : Console_config.console =
  {
    id = "mgba";
    name = "mGBA";
    backend = Mgba { port = 47810 };
    watch_port = None;
  }

let consoles = [ console_a; mgba ]

let switch ?(capture = "0") ?fourcc serial : Daemon_process.backend =
  Switch { serial; frames = Capture { device = capture; fourcc } }

let test_backend_of_console_propagates_fourcc _ =
  let with_fourcc : Console_config.console =
    {
      console_a with
      backend =
        Switch
          {
            serial = Some "/dev/cu.board-a";
            capture = "/dev/video0";
            capture_fourcc = Some "YUYV";
          };
    }
  in
  assert_that
    (Console_hold.backend_of_console with_fourcc)
    (equal_to
       (Daemon_process.Switch
          {
            serial = Some "/dev/cu.board-a";
            frames = Capture { device = "/dev/video0"; fourcc = Some "YUYV" };
          }));
  assert_that
    (Console_hold.backend_of_console console_a)
    (equal_to
       (Daemon_process.Switch
          {
            serial = Some "/dev/cu.board-a";
            frames = Capture { device = "0"; fourcc = None };
          }))

let temp_root () =
  let root = Filename.temp_file "console_hold_" "" in
  Sys.remove root;
  root

let test_configured_switch _ =
  assert_that
    (Console_hold.key consoles (switch ~capture:"1" (Some "/dev/cu.board-a")))
    (is_some_and (equal_to "console-a"))

let test_unconfigured_board _ =
  assert_that
    (Console_hold.key consoles (switch (Some "/dev/cu.board-b")))
    (is_some_and (equal_to (Claim.key_of_serial "/dev/cu.board-b")))

let test_configured_mgba _ =
  assert_that
    (Console_hold.key consoles (Mgba { port = 47810 }))
    (is_some_and (equal_to "mgba"))

let test_unconfigured_mgba _ =
  assert_that
    (Console_hold.key consoles (Mgba { port = 47811 }))
    (is_some_and (equal_to "mgba-47811"))

let test_dry_run_key _ =
  assert_that (Console_hold.key consoles (switch None)) is_none

let test_console_id_configured _ =
  assert_that
    (Console_hold.console_id consoles (switch (Some "/dev/cu.board-a")))
    (is_some_and (equal_to "console-a"))

let test_console_id_unconfigured _ =
  assert_that
    (Console_hold.console_id consoles (switch (Some "/dev/cu.board-b")))
    is_none

let test_console_id_dry_run _ =
  assert_that (Console_hold.console_id consoles (switch None)) is_none

let hold root backend body =
  Console_hold.with_target ~root ~consoles backend ~kind:R.Run ~id:"run-1"
    ~busy:(fun e -> failwith ("busy: " ^ e))
    body

let state root = Claim.read ~root "console-a"

let held : Claim.state matcher =
  matching ~msg:"Held"
    (function Claim.Held v -> Some v.holder.id | _ -> None)
    (equal_to "run-1")

let test_held_during_body _ =
  let root = temp_root () in
  assert_that
    (hold root (switch (Some "/dev/cu.board-a")) (fun _ -> state root))
    (is_ok_and_holds held)

let test_released_after _ =
  let root = temp_root () in
  ignore (hold root (switch (Some "/dev/cu.board-a")) ignore);
  assert_that (state root) (equal_to Claim.Free)

let test_target_backend _ =
  let root = temp_root () in
  let backend = switch (Some "/dev/cu.board-a") in
  assert_that
    (hold root backend Daemon_process.target_backend)
    (is_ok_and_holds (equal_to backend))

let test_busy_while_held _ =
  let root = temp_root () in
  let backend = switch (Some "/dev/cu.board-a") in
  let second _ =
    Console_hold.with_target ~root ~consoles backend ~kind:R.Run ~id:"run-2"
      ~busy:(fun e -> Error e)
      (fun _ -> Ok ())
  in
  (* Ok (the outer body's) of Ok (the inner hold's) of its busy's Error. *)
  assert_that (hold root backend second)
    (is_ok_and_holds
       (is_ok_and_holds
          (is_error_and_holds (contains_substring "console console-a"))))

let test_off_is_busy _ =
  let root = temp_root () in
  ignore
    (Console_claim.Console_access.turn_off ~root "console-a" ~owner:"bob"
       ~note:"cartridge swap");
  assert_that
    (Console_hold.with_target ~root ~consoles
       (switch (Some "/dev/cu.board-a"))
       ~kind:R.Run ~id:"run-1"
       ~busy:(fun e -> Error e)
       (fun _ -> Ok ()))
    (is_ok_and_holds (is_error_and_holds (contains_substring "is off (by bob")))

let test_dry_run_takes_none _ =
  let root = temp_root () in
  assert_that
    (hold root (switch None) (fun _ -> Claim.list ~root))
    (is_ok_and_holds is_empty)

(* A toggle a person put in force holds only until the next run, which
   applies its own default; a session keeps it. *)
let toggle_after kind =
  let root = temp_root () in
  let toggle = Console_claim.Keepawake_toggle.turned ~on:false None in
  ignore
    (Console_claim.Keepawake_toggle.set ~root "console-a" ~owner:"bob" toggle);
  ignore
    (Console_hold.with_target ~root ~consoles
       (switch (Some "/dev/cu.board-a"))
       ~kind ~id:"run-1"
       ~busy:(fun e -> failwith ("busy: " ^ e))
       ignore);
  Console_claim.Keepawake_toggle.read ~root "console-a"

let test_run_ends_toggle _ =
  assert_that (toggle_after R.Run) (is_ok_and_holds is_none)

let test_session_keeps_toggle _ =
  assert_that (toggle_after R.Session) (is_ok_and_holds (is_some_and __))

let test_run_id _ =
  assert_that
    (String.starts_with ~prefix:"frlg.mail_glitch-2"
       (Console_hold.run_id "frlg.mail_glitch"))
    (equal_to true)

let test_inherited_claim _ =
  let root = temp_root () in
  match Claim.take ~root "console-a" ~kind:R.Run ~id:"seq-1" ~owner:"test" with
  | Error e -> assert_failure ("take failed: " ^ e)
  | Ok held_claim ->
      let inner =
        Console_hold.with_inherited_claim held_claim (fun () ->
            hold root (switch (Some "/dev/cu.board-a")) (fun _ -> state root))
      in
      let after = state root in
      Claim.release held_claim;
      assert_that inner
        (is_ok_and_holds
           (matching ~msg:"Held by seq-1"
              (function Claim.Held v -> Some v.holder.id | _ -> None)
              (equal_to "seq-1")));
      assert_that after
        (matching ~msg:"Still held by seq-1 after inner finishes"
           (function Claim.Held v -> Some v.holder.id | _ -> None)
           (equal_to "seq-1"))

let () =
  run_test_tt_main
    ("console_hold"
    >::: [
           "backend_of_console propagates capture_fourcc"
           >:: test_backend_of_console_propagates_fourcc;
           "a configured board is its console's ID, any capture card"
           >:: test_configured_switch;
           "an unconfigured board is its serial's key"
           >:: test_unconfigured_board;
           "a configured mGBA is its console's ID" >:: test_configured_mgba;
           "an unconfigured mGBA is mgba-<port>" >:: test_unconfigured_mgba;
           "a dry run has no key" >:: test_dry_run_key;
           "a configured board is its console" >:: test_console_id_configured;
           "an unconfigured board is no console"
           >:: test_console_id_unconfigured;
           "a dry run drives no console" >:: test_console_id_dry_run;
           "the claim is held during the body" >:: test_held_during_body;
           "the claim is released after" >:: test_released_after;
           "the target drives the backend given" >:: test_target_backend;
           "a second hold is busy while the first runs" >:: test_busy_while_held;
           "an Off console is busy, with its note" >:: test_off_is_busy;
           "a dry run takes no claim" >:: test_dry_run_takes_none;
           "a run ID is the label and the time" >:: test_run_id;
           "a run ends the keep-awake toggle" >:: test_run_ends_toggle;
           "a session keeps the keep-awake toggle" >:: test_session_keeps_toggle;
           "an inherited claim is reused without contending or releasing"
           >:: test_inherited_claim;
         ])
