(* Unit tests for Swsh_actions.Flying_taxi: the presses from the overworld to
   a taxi's landing, and the named places they are read from. *)

open OUnit2
open Matchers
module Taxi = Swsh_actions.Flying_taxi
module Failure = Engine_run.Failure

let show (b : Wire.button) =
  match b with A -> "A" | Down -> "Down" | X -> "X" | _ -> "other"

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
    (lines [ "menu"; "Down"; "A"; "X"; "270/250"; "90/90"; "A"; "A"; "land" ])

let test_bad_nudge_stops _ =
  let steps, seen = fake ~bad_heading:90. () in
  assert_that
    (Taxi.run steps [ { heading = 90.; hold_ms = 90 } ])
    (is_error_and_holds
       (field
          (fun (c : Failure.cause) -> c.code)
          (equal_to ~printer:Fun.id "taxi_cursor")));
  assert_that (seen ()) (lines [ "menu"; "Down"; "A"; "X" ])

let show_nudges nudges =
  String.concat "; "
    (List.map
       (fun (n : Taxi.nudge) -> Printf.sprintf "%.0f/%d" n.heading n.hold_ms)
       nudges)

(* Compared as printed, so headings match to the whole degree. *)
let nudges expected =
  field show_nudges (equal_to ~printer:Fun.id (show_nudges expected))

(* 160 px at 1.6 px per ms is a 100 ms hold. *)
let test_offsets _ =
  let o : Taxi.point = { x = 500; y = 500 } in
  let at x y : Taxi.point = { x; y } in
  assert_that
    (Taxi.nudges_between o (at 500 340))
    (nudges [ { Taxi.heading = 0.; hold_ms = 100 } ]);
  assert_that
    (Taxi.nudges_between o (at 660 500))
    (nudges [ { Taxi.heading = 90.; hold_ms = 100 } ]);
  assert_that
    (Taxi.nudges_between o (at 500 660))
    (nudges [ { Taxi.heading = 180.; hold_ms = 100 } ]);
  assert_that
    (Taxi.nudges_between o (at 340 500))
    (nudges [ { Taxi.heading = 270.; hold_ms = 100 } ]);
  (* A 3-4-5 triangle: 96 right and 128 down is 160 px, south of east. *)
  assert_that
    (Taxi.nudges_between o (at 596 628))
    (nudges [ { Taxi.heading = 143.; hold_ms = 100 } ]);
  assert_that
    (Taxi.nudges_between o (at 404 372))
    (nudges [ { Taxi.heading = 323.; hold_ms = 100 } ]);
  assert_that (Taxi.nudges_between o o) (nudges [])

let test_named_places _ =
  assert_that
    (Taxi.nudges ~from:"motostoke" ~destination:"motostoke_west_pokemon_center")
    (is_ok_and_holds (nudges [ { Taxi.heading = 270.; hold_ms = 160 } ]));
  assert_that
    (Taxi.nudges ~from:"turffield" ~destination:"turffield")
    (is_ok_and_holds (nudges []));
  assert_that
    (Taxi.nudges ~from:"nowhere" ~destination:"turffield")
    (is_error_and_holds (contains_substring "known: turffield"));
  assert_that (Taxi.nudges ~from:"turffield" ~destination:"nowhere") is_error

let test_args _ =
  assert_that
    (Taxi.nudges_of_args
       [
         ("from", `String "motostoke");
         ("to", `String "motostoke_west_pokemon_center");
       ])
    (is_ok_and_holds (nudges [ { Taxi.heading = 270.; hold_ms = 160 } ]));
  assert_that (Taxi.nudges_of_args [ ("to", `String "motostoke") ]) is_error;
  assert_that (Taxi.nudges_of_args [ ("from", `String "motostoke") ]) is_error;
  assert_that
    (Taxi.nudges_of_args [ ("from", `String "motostoke"); ("to", `Int 3) ])
    is_error

let () =
  run_test_tt_main
    ("flying_taxi"
    >::: [
           "run" >:: test_run;
           "bad nudge stops" >:: test_bad_nudge_stops;
           "offsets" >:: test_offsets;
           "named places" >:: test_named_places;
           "args" >:: test_args;
         ])
