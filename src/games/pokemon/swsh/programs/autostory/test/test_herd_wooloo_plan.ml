(* The herd_wooloo plan event: its side, what it rejects, and how the plan
   prints it. *)

open OUnit2
open Matchers

let decode args =
  match Swsh_plan_format.action_of_plan ~game:"swsh" "herd_wooloo" with
  | None -> failwith "missing herd_wooloo decoder"
  | Some decode -> decode ~where:"args." args

let herd_of args =
  match decode args with
  | Ok (Swsh_rules.Action.Herd_wooloo herd) -> herd
  | Ok _ -> failwith "expected herd_wooloo"
  | Error reason -> failwith reason

let side =
  equal_to ~printer:(fun s ->
      Option.fold ~none:"whole pen" ~some:Swsh_rules.side_name s)

let test_side _ =
  assert_that (herd_of []).side (side None);
  assert_that (herd_of [ ("side", `String "west") ]).side
    (side (Some Swsh_rules.West));
  assert_that (herd_of [ ("side", `String "east") ]).side
    (side (Some Swsh_rules.East))

let rejected args expected =
  match decode args with
  | Ok _ -> assert_failure "bad herd_wooloo args accepted"
  | Error reason -> assert_that reason (contains_substring expected)

let test_rejects _ =
  rejected [ ("side", `String "left") ] "args.side must be west or east";
  rejected [ ("side", `Int 1) ] "side";
  rejected [ ("lanes", `Int 2) ] "lanes"

let printed side = Swsh_rules.Action.to_string (Herd_wooloo { side })

let test_prints _ =
  assert_that (printed None) (equal_to ~printer:Fun.id "herd Wooloo");
  assert_that
    (printed (Some Swsh_rules.East))
    (equal_to ~printer:Fun.id "herd Wooloo (the east side)")

let () =
  run_test_tt_main
    ("herd_wooloo plan"
    >::: [
           "side" >:: test_side;
           "rejects" >:: test_rejects;
           "prints" >:: test_prints;
         ])
