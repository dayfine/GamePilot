(* The herd_wooloo plan event: its defaults, its counts, its side, what it
   rejects, and how the plan prints it. *)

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

let counts expected =
  equal_to
    ~printer:(fun l -> String.concat " " (List.map string_of_int l))
    expected

let all (h : Swsh_rules.herd) =
  [ h.max_steps; h.stall_steps; h.lanes; h.step_ms; h.lane_ms; h.max_sweeps ]

let test_defaults _ =
  assert_that (all (herd_of [])) (counts [ 600; 15; 4; 500; 1000; 3 ])

let test_south_wall _ =
  assert_that (herd_of []).south_wall (equal_to false);
  assert_that (herd_of [ ("south_wall", `Bool true) ]).south_wall
    (equal_to true)

let side =
  equal_to ~printer:(fun s ->
      Option.fold ~none:"whole pen" ~some:Swsh_rules.side_name s)

let test_side _ =
  assert_that (herd_of []).side (side None);
  assert_that (herd_of [ ("side", `String "west") ]).side
    (side (Some Swsh_rules.West));
  assert_that (herd_of [ ("side", `String "east") ]).side
    (side (Some Swsh_rules.East))

let test_counts _ =
  assert_that
    (all
       (herd_of
          [
            ("max_steps", `Int 80);
            ("stall_steps", `Int 12);
            ("lanes", `Int 3);
            ("step_ms", `Int 400);
            ("lane_ms", `Int 1400);
            ("max_sweeps", `Int 2);
          ]))
    (counts [ 80; 12; 3; 400; 1400; 2 ]);
  assert_that
    (all (herd_of [ ("lanes", `Int 5) ]))
    (counts [ 600; 15; 5; 500; 1000; 3 ])

let rejected args expected =
  match decode args with
  | Ok _ -> assert_failure "bad herd_wooloo args accepted"
  | Error reason -> assert_that reason (contains_substring expected)

let test_rejects _ =
  rejected [ ("max_steps", `Int 0) ] "args.max_steps must be positive";
  rejected [ ("stall_steps", `Int (-3)) ] "args.stall_steps must be positive";
  rejected [ ("max_steps", `String "many") ] "max_steps";
  rejected [ ("lanes", `Int 0) ] "args.lanes must be positive";
  rejected [ ("lane_ms", `Int (-1)) ] "args.lane_ms must be positive";
  rejected [ ("step_ms", `Int 0) ] "args.step_ms must be positive";
  rejected [ ("max_sweeps", `Int 0) ] "args.max_sweeps must be positive";
  rejected [ ("south_wall", `Int 1) ] "south_wall";
  rejected [ ("side", `String "left") ] "args.side must be west or east";
  rejected [ ("side", `Int 1) ] "side";
  rejected [ ("pens", `Int 2) ] "pens"

let printed side =
  Swsh_rules.Action.to_string
    (Herd_wooloo
       {
         max_steps = 600;
         stall_steps = 15;
         lanes = 4;
         step_ms = 500;
         lane_ms = 1000;
         max_sweeps = 3;
         south_wall = false;
         side;
       })

let test_prints _ =
  assert_that (printed None)
    (equal_to ~printer:Fun.id
       "herd Wooloo (4 lanes 1000 ms apart from the start row, in 500 ms \
        steps; at most 600 steps, 15 without progress, 3 sweeps without \
        progress)");
  assert_that
    (printed (Some Swsh_rules.East))
    (equal_to ~printer:Fun.id
       "herd Wooloo (4 lanes 1000 ms apart from the start row, in 500 ms \
        steps; at most 600 steps, 15 without progress, 3 sweeps without \
        progress; the east side)")

let () =
  run_test_tt_main
    ("herd_wooloo plan"
    >::: [
           "defaults" >:: test_defaults;
           "counts" >:: test_counts;
           "south wall" >:: test_south_wall;
           "side" >:: test_side;
           "rejects" >:: test_rejects;
           "prints" >:: test_prints;
         ])
