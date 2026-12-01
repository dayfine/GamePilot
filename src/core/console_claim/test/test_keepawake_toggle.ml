(* Keepawake_toggle: the toggle kept in console.json under a temp claims root
   (no daemon: telling one is Live_run.Keepawake_control's), what [turned]
   fills in, and its history line. *)

open OUnit2
open Matchers
module Toggle = Console_claim.Keepawake_toggle
module Claim = Console_claim.Claim
module R = Console_claim.Claim_record

type setting = Toggle.setting = { on : bool; seconds : int; key : string }
[@@deriving show, test_matcher]

type toggled = Toggle.toggled = { setting : setting; by : string; at_ms : int }
[@@deriving show, test_matcher]

let temp_root () =
  let root = Filename.temp_file "keepawake_toggle_" "" in
  Sys.remove root;
  Unix.mkdir root 0o755;
  root

let off_b = { on = false; seconds = 300; key = "B" }

let test_none_at_first _ =
  assert_that (Toggle.read ~root:(temp_root ()) "B") (is_ok_and_holds is_none)

let test_set_reads_back _ =
  let root = temp_root () in
  ignore (Toggle.set ~root "B" ~owner:"bob" off_b);
  assert_that (Toggle.read ~root "B")
    (is_ok_and_holds
       (is_some_and
          (match_toggled
             ~setting:(equal_to ~printer:show_setting off_b)
             ~by:(equal_to "bob") ~at_ms:__)))

let test_set_keeps_other_fields _ =
  let root = temp_root () in
  ignore (Toggle.set ~root "B" ~owner:"bob" off_b);
  let path = Filename.concat (Filename.concat root "B") "console.json" in
  let with_game =
    match Yojson.Safe.from_file path with
    | `Assoc fields -> `Assoc (("game", `String "plza") :: fields)
    | j -> j
  in
  Yojson.Safe.to_file path with_game;
  ignore (Toggle.set ~root "B" ~owner:"bob" { off_b with on = true });
  assert_that
    (Yojson.Safe.Util.member "game" (Yojson.Safe.from_file path))
    (equal_to ~printer:Yojson.Safe.to_string (`String "plza"))

let test_clear_ends_it _ =
  let root = temp_root () in
  ignore (Toggle.set ~root "B" ~owner:"bob" off_b);
  ignore (Toggle.clear ~root "B");
  assert_that (Toggle.read ~root "B") (is_ok_and_holds is_none)

let test_bad_seconds_refused _ =
  assert_that
    (Toggle.set ~root:(temp_root ()) "B" ~owner:"bob" { off_b with seconds = 0 })
    is_error

let test_set_in_history _ =
  let root = temp_root () in
  ignore (Toggle.set ~root "B" ~owner:"bob" off_b);
  assert_that
    (Result.map
       (List.map (fun (l : R.line) -> R.describe l.event))
       (Claim.history ~root "B"))
    (is_ok_and_holds (equal_to [ "keep-awake off by bob" ]))

let test_history_line_round_trips _ =
  let line : R.line =
    {
      t_ms = 5;
      event =
        Keepawake_set { owner = "bob"; on = true; seconds = 180; key = "B" };
    }
  in
  assert_that
    (Result.map R.line_json (R.line_of_json (R.line_json line)))
    (is_ok_and_holds
       (equal_to ~printer:Yojson.Safe.to_string (R.line_json line)))

let last_toggle = Some { setting = off_b; by = "bob"; at_ms = 0 }

let test_turned_defaults _ =
  assert_that
    (Toggle.turned ~on:true None)
    (equal_to ~printer:show_setting
       { on = true; seconds = 180; key = "RStickNudge" })

let test_turned_keeps_last _ =
  assert_that
    (Toggle.turned ~on:true last_toggle)
    (equal_to ~printer:show_setting { off_b with on = true })

let test_turned_given_wins _ =
  assert_that
    (Toggle.turned ~on:true ~seconds:60 ~key:"A" last_toggle)
    (equal_to ~printer:show_setting { on = true; seconds = 60; key = "A" })

let () =
  run_test_tt_main
    ("keepawake_toggle"
    >::: [
           "no toggle at first" >:: test_none_at_first;
           "a set reads back with who set it" >:: test_set_reads_back;
           "a set keeps console.json's other fields"
           >:: test_set_keeps_other_fields;
           "clear (the next run) ends it" >:: test_clear_ends_it;
           "seconds outside 1..86400 are refused" >:: test_bad_seconds_refused;
           "a set is a line in the history" >:: test_set_in_history;
           "the history line round-trips" >:: test_history_line_round_trips;
           "on with nothing before: RStickNudge after 180 s"
           >:: test_turned_defaults;
           "on keeps the last toggle's seconds and key"
           >:: test_turned_keeps_last;
           "given seconds and key win" >:: test_turned_given_wins;
         ])
