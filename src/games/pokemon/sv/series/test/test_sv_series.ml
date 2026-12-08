(* Tests for Sv_series.Checkpoint_series: plan loading, validation, single-run
   policy checks, and daemon-run outcome adapters. *)

open Sv_series
module Trials = Engine_run.Checkpoint_trials

let fail msg =
  prerr_endline ("FAIL: " ^ msg);
  exit 1

let assert_eq ~name ~expected ~actual =
  if expected <> actual then fail (Printf.sprintf "%s: mismatch" name)

let plan_json ~game ~id ~title =
  Printf.sprintf
    {|{
  "format": "gamepilot-checkpoint/1",
  "game": %S,
  "execution": {},
  "metadata": {
    "phase": "testing"
  },
  "checkpoint": {
    "id": %S,
    "title": %S,
    "events": [
      {"id": "step", "kind": "game_action", "action": "noop", "why": "test"}
    ]
  }
}|}
    game id title

let with_temp_plan ~filename body f =
  let dir = Filename.temp_dir "sv_series_test_" "" in
  let path = Filename.concat dir filename in
  let oc = open_out path in
  output_string oc body;
  close_out oc;
  Fun.protect
    ~finally:(fun () ->
      (try Sys.remove path with Sys_error _ -> ());
      try Sys.rmdir dir with Sys_error _ -> ())
    (fun () -> f dir path)

let test_load_valid_plan () =
  let body = plan_json ~game:"sv" ~id:"01-demo" ~title:"Demo checkpoint" in
  with_temp_plan ~filename:"01-demo.plan.json" body (fun dir _ ->
      match Checkpoint_series.load_title ~plan_dir:dir "01-demo" with
      | Error e -> fail ("load_title: " ^ e)
      | Ok (id, title) ->
          assert_eq ~name:"id" ~expected:"01-demo" ~actual:id;
          assert_eq ~name:"title" ~expected:"Demo checkpoint" ~actual:title)

let test_rejects_wrong_game () =
  let body = plan_json ~game:"bdsp" ~id:"01-demo" ~title:"Wrong game" in
  with_temp_plan ~filename:"01-demo.plan.json" body (fun _ path ->
      match Checkpoint_series.read_plan path with
      | Ok _ -> fail "expected non-sv plan to be rejected"
      | Error _ -> ())

let test_rejects_id_mismatch () =
  let body = plan_json ~game:"sv" ~id:"other-id" ~title:"Mismatch" in
  with_temp_plan ~filename:"01-demo.plan.json" body (fun dir _ ->
      match Checkpoint_series.load_plan ~plan_dir:dir "01-demo" with
      | Ok _ -> fail "expected id mismatch to be rejected"
      | Error _ -> ())

let test_check_plans_stops_on_error () =
  let body = plan_json ~game:"sv" ~id:"01-demo" ~title:"Demo" in
  with_temp_plan ~filename:"01-demo.plan.json" body (fun dir _ ->
      let plan =
        Result.get_ok (Checkpoint_series.load_plan ~plan_dir:dir "01-demo")
      in
      assert_eq ~name:"check_plans ok" ~expected:(Ok ())
        ~actual:(Checkpoint_series.check_plans (fun _ -> Ok ()) [ plan ]);
      assert_eq ~name:"check_plans err" ~expected:(Error "bad")
        ~actual:(Checkpoint_series.check_plans (fun _ -> Error "bad") [ plan ]))

let test_single_run_policy () =
  (match Checkpoint_series.single_run_policy ~program_name:"demo" None with
  | Ok p -> assert_eq ~name:"default runs" ~expected:1 ~actual:p.runs
  | Error e -> fail ("single_run_policy None: " ^ e));
  (match Checkpoint_series.single_run_policy ~program_name:"demo" (Some 1) with
  | Ok p -> assert_eq ~name:"runs=1" ~expected:1 ~actual:p.runs
  | Error e -> fail ("single_run_policy 1: " ^ e));
  match Checkpoint_series.single_run_policy ~program_name:"demo" (Some 2) with
  | Ok _ -> fail "expected runs=2 to be rejected"
  | Error msg ->
      assert_eq ~name:"error msg" ~expected:"demo runs one attempt at a time"
        ~actual:msg

let test_outcome_adapters () =
  let err =
    Checkpoint_series.failed ~repeats:true ~at:"step" ~reason:"timed out"
  in
  assert_eq ~name:"result_of ok" ~expected:(Ok ())
    ~actual:(Checkpoint_series.result_of (Ok ()));
  assert_eq ~name:"result_of err"
    ~expected:(Error ("step", "timed out"))
    ~actual:(Checkpoint_series.result_of err);
  assert_eq ~name:"trial_of ok" ~expected:Trials.Passed
    ~actual:(Checkpoint_series.trial_of (Ok ()));
  assert_eq ~name:"trial_of err"
    ~expected:(Trials.Failed { at = "step"; repeats = true })
    ~actual:(Checkpoint_series.trial_of err)

let () =
  test_load_valid_plan ();
  test_rejects_wrong_game ();
  test_rejects_id_mismatch ();
  test_check_plans_stops_on_error ();
  test_single_run_policy ();
  test_outcome_adapters ();
  print_endline "test_sv_series: OK"
