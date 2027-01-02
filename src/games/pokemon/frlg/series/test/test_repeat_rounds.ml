(* What a plan's metadata.repeat makes of its passing rounds: the plan is read
   from JSON and the rounds are given, so no game runs. *)

open OUnit2
open Matchers
open Engine_series.Round_trials

let plan repeat =
  Printf.sprintf
    {|{"format": "gamepilot-checkpoint/1", "game": "frlg",
       "checkpoint": {"id": "cp", "title": "cp", "start": {"anywhere": "outdoors"}, "events": []},
       "execution": {"menu": "full"},
       "metadata": {"repeat": %s}}|}
    repeat

let repeat_of json =
  let open Pokemon_engine in
  match
    Plan_decode.decode ~source:"cp.plan.json"
      (Yojson.Safe.from_string (plan json))
  with
  | Ok { Plan.repeat = Some r; _ } -> r
  | Ok _ -> assert_failure "the plan has no repeat"
  | Error e -> assert_failure e

let short = Round_passed { goal_met = false }

let enough =
  {|{"until": {"caught": {"at_least": 60}}, "max_rounds": 2, "rounds_are_enough": true}|}

let not_enough = {|{"until": {"caught": {"at_least": 60}}, "max_rounds": 2}|}

let decide ?(grind_capped = false) ?(nothing_left = false) json rounds =
  let r = repeat_of json in
  Frlg_series.Checkpoint_series.decide_rounds ~max_rounds:r.max_rounds
    ~grind_capped ~nothing_left r rounds

let case name actual expected =
  name >:: fun _ -> assert_that (actual ()) (equal_to expected)

let tests =
  [
    case "rounds_are_enough: the last round passes short of the goal"
      (fun () -> decide enough [ short; short ])
      (Capped { rounds = 2 });
    case "rounds_are_enough: a round left still runs"
      (fun () -> decide enough [ short ])
      (Next_round 2);
    case "rounds_are_enough: nothing left stops early without extra rounds"
      (fun () -> decide ~nothing_left:true enough [ short ])
      (Capped { rounds = 1 });
    case "without rounds_are_enough, nothing_left does not stop early"
      (fun () -> decide ~nothing_left:true not_enough [ short ])
      (Next_round 2);
    case "rounds_are_enough: a failed round still stops"
      (fun () -> decide enough [ short; Round_failed "fainted" ])
      (Stopped "round 2 failed: fainted");
    case "without it, the last round short of the goal stops"
      (fun () -> decide not_enough [ short; short ])
      (Stopped "goal not met after 2 rounds");
    case "without it, a grind cap still makes the last round pass"
      (fun () -> decide ~grind_capped:true not_enough [ short; short ])
      (Capped { rounds = 2 });
  ]

let () = run_test_tt_main ("repeat_rounds" >::: tests)
