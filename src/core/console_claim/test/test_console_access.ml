(* Console_access: Off and reservations under a temp claims root, and what
   [admit] lets through. *)

open OUnit2
open Matchers
module Access = Console_claim.Console_access
module Claim = Console_claim.Claim
module R = Console_claim.Claim_record

let temp_root () =
  let root = Filename.temp_file "console_access_" "" in
  Sys.remove root;
  Unix.mkdir root 0o755;
  root

let off_by_bob root =
  ignore (Access.turn_off ~root "B" ~owner:"bob" ~note:"cartridge swap")

let reserved_for_plza root =
  ignore
    (Access.reserve ~root "B" ~for_owner:"plza" ~owner:"bob" ~note:"story run")

let admit ?(override = false) root owner =
  Access.admit ~root "B" ~owner ~override

let refusal r = match r with Error e -> e | Ok () -> "admitted"
let test_free_admits _ = assert_that (admit (temp_root ()) "bob") is_ok

let test_off_refuses _ =
  let root = temp_root () in
  off_by_bob root;
  assert_that (refusal (admit root "bob")) (contains_substring "is off (by bob")

let test_off_note _ =
  let root = temp_root () in
  off_by_bob root;
  assert_that (refusal (admit root "bob")) (contains_substring "cartridge swap")

let test_override_not_past_off _ =
  let root = temp_root () in
  off_by_bob root;
  assert_that (admit ~override:true root "bob") is_error

let test_on_admits _ =
  let root = temp_root () in
  off_by_bob root;
  ignore (Access.turn_on ~root "B" ~owner:"bob");
  assert_that (admit root "bob") is_ok

let test_on_when_not_off _ =
  assert_that
    (Access.turn_on ~root:(temp_root ()) "B" ~owner:"bob")
    (is_error_and_holds (equal_to "console B is not off"))

let test_reserved_owner_admitted _ =
  let root = temp_root () in
  reserved_for_plza root;
  assert_that (admit root "plza") is_ok

let test_reserved_other_refused _ =
  let root = temp_root () in
  reserved_for_plza root;
  assert_that
    (refusal (admit root "bdsp"))
    (contains_substring "reserved for plza")

let test_override_admits _ =
  let root = temp_root () in
  reserved_for_plza root;
  assert_that (admit ~override:true root "bdsp") is_ok

let last_event root =
  match Claim.history ~root "B" with
  | Ok lines when lines <> [] ->
      Some (List.nth lines (List.length lines - 1)).event
  | _ -> None

let event_printer = function None -> "none" | Some e -> R.describe e

let test_override_logged _ =
  let root = temp_root () in
  reserved_for_plza root;
  ignore (admit ~override:true root "bdsp");
  assert_that (last_event root)
    (equal_to ~printer:event_printer
       (Some (R.Overridden { owner = "bdsp"; for_owner = "plza" })))

let test_release_admits _ =
  let root = temp_root () in
  reserved_for_plza root;
  ignore (Access.end_reservation ~root "B" ~owner:"bob");
  assert_that (admit root "bdsp") is_ok

let test_off_in_history _ =
  let root = temp_root () in
  off_by_bob root;
  assert_that (last_event root)
    (equal_to ~printer:event_printer
       (Some (R.Turned_off { owner = "bob"; note = "cartridge swap" })))

let event_round_trip event = R.line_of_json (R.line_json { t_ms = 1; event })

let round_trip_case name event =
  name >:: fun _ ->
  assert_that
    (Result.map (fun (l : R.line) -> l.event) (event_round_trip event))
    (is_ok_and_holds (equal_to ~printer:R.describe event))

let () =
  run_test_tt_main
    ("console_access"
    >::: [
           "a console with neither admits" >:: test_free_admits;
           "Off refuses, naming who" >:: test_off_refuses;
           "Off's refusal carries its note" >:: test_off_note;
           "--override does not pass Off" >:: test_override_not_past_off;
           "on again admits" >:: test_on_admits;
           "on when not off is an error" >:: test_on_when_not_off;
           "the reservation's owner is admitted"
           >:: test_reserved_owner_admitted;
           "anyone else is refused" >:: test_reserved_other_refused;
           "--override admits anyone else" >:: test_override_admits;
           "an override is in the history" >:: test_override_logged;
           "release admits anyone" >:: test_release_admits;
           "Off is in the history" >:: test_off_in_history;
           round_trip_case "off reads back"
             (R.Turned_off { owner = "a"; note = "n" });
           round_trip_case "on reads back" (R.Turned_on { owner = "a" });
           round_trip_case "reserved reads back"
             (R.Reserved { for_owner = "p"; owner = "a"; note = "n" });
           round_trip_case "reservation_ended reads back"
             (R.Reservation_ended { owner = "a" });
           round_trip_case "overridden reads back"
             (R.Overridden { owner = "a"; for_owner = "p" });
         ])
