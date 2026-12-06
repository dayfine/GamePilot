(* Unit tests for Swsh_autostory.Flying_taxi: the presses from the overworld to
   a taxi's landing, and the named places they are read from. *)

open OUnit2
open Matchers
module Taxi = Swsh_autostory.Flying_taxi
module Failure = Engine_run.Failure

let show (b : Wire.button) =
  match b with A -> "A" | Down -> "Down" | _ -> "other"

let lines = equal_to ~printer:(String.concat " ")

(* Stands in for the game: records each step as a line, and fails the nudge
   toward [bad_heading] when one is given. *)
let fake ?bad_heading () =
  let seen = ref [] in
  let note s = seen := s :: !seen in
  let steps : Taxi.game_steps =
    {
      open_menu =
        (fun () ->
          note "menu";
          Ok ());
      press = (fun b _ -> note (show b));
      nudge =
        (fun h ms ->
          if Some h = bad_heading then Error (Failure.cause "taxi_cursor" "bad")
          else (
            note (Printf.sprintf "%.0f/%d" h ms);
            Ok ()));
      wait_for_landing =
        (fun () ->
          note "land";
          Ok ());
      log = ignore;
    }
  in
  (steps, fun () -> List.rev !seen)

let test_run _ =
  let steps, seen = fake () in
  assert_that
    (Taxi.run steps
       [ { heading = 270.; hold_ms = 250 }; { heading = 90.; hold_ms = 90 } ])
    is_ok;
  assert_that (seen ())
    (lines [ "menu"; "Down"; "A"; "270/250"; "90/90"; "A"; "A"; "land" ])

let test_bad_nudge_stops _ =
  let steps, seen = fake ~bad_heading:90. () in
  assert_that
    (Taxi.run steps [ { heading = 90.; hold_ms = 90 } ])
    (is_error_and_holds
       (field
          (fun (c : Failure.cause) -> c.code)
          (equal_to ~printer:Fun.id "taxi_cursor")));
  assert_that (seen ()) (lines [ "menu"; "Down"; "A" ])

let show_nudges nudges =
  String.concat "; "
    (List.map
       (fun (n : Taxi.nudge) -> Printf.sprintf "%.0f/%d" n.heading n.hold_ms)
       nudges)

let test_args _ =
  assert_that
    (Taxi.nudges_of_args [ ("to", `String "motostoke_west_pokemon_center") ])
    (is_ok_and_holds
       (equal_to ~printer:show_nudges
          [
            { Taxi.heading = 270.; hold_ms = 250 };
            { heading = 90.; hold_ms = 90 };
          ]));
  assert_that (Taxi.nudges_of_args []) is_error;
  assert_that (Taxi.nudges_of_args [ ("to", `String "nowhere") ]) is_error;
  assert_that (Taxi.nudges_of_args [ ("to", `Int 3) ]) is_error

let () =
  run_test_tt_main
    ("flying_taxi"
    >::: [
           "run" >:: test_run;
           "bad nudge stops" >:: test_bad_nudge_stops;
           "args" >:: test_args;
         ])
