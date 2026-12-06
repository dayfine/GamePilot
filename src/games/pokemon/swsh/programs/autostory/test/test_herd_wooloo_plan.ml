(* The herd_wooloo plan event: its defaults, its two counts, what it rejects,
   and how the plan prints it. *)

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

let counts = equal_to ~printer:(fun (a, b) -> Printf.sprintf "%d %d" a b)
let pair (h : Swsh_rules.herd) = (h.max_steps, h.stall_steps)
let test_defaults _ = assert_that (pair (herd_of [])) (counts (150, 30))

let test_counts _ =
  assert_that
    (pair (herd_of [ ("max_steps", `Int 80); ("stall_steps", `Int 12) ]))
    (counts (80, 12));
  assert_that (pair (herd_of [ ("stall_steps", `Int 5) ])) (counts (150, 5))

let rejected args expected =
  match decode args with
  | Ok _ -> assert_failure "bad herd_wooloo args accepted"
  | Error reason -> assert_that reason (contains_substring expected)

let test_rejects _ =
  rejected [ ("max_steps", `Int 0) ] "args.max_steps must be positive";
  rejected [ ("stall_steps", `Int (-3)) ] "args.stall_steps must be positive";
  rejected [ ("max_steps", `String "many") ] "max_steps";
  rejected [ ("pens", `Int 2) ] "pens"

let test_prints _ =
  assert_that
    (Swsh_rules.Action.to_string
       (Herd_wooloo { max_steps = 150; stall_steps = 30 }))
    (equal_to ~printer:Fun.id
       "herd Wooloo (at most 150 steps, 30 without progress)")

let () =
  run_test_tt_main
    ("herd_wooloo plan"
    >::: [
           "defaults" >:: test_defaults;
           "counts" >:: test_counts;
           "rejects" >:: test_rejects;
           "prints" >:: test_prints;
         ])
