(* The runner's start check (Engine_run.Start_place) over the toy game: verifies
   the player stands at [checkpoint.start] before event 1, moves there through
   [move_to_start] when read elsewhere, and fails before any event runs when the
   move fails or the start still does not hold. The fake game stands in for a
   game's position reader, start mover and event handlers. *)

open OUnit2
open Matchers
open Toy_game
open Toy_engine

type cause = Engine_run.Failure.cause = {
  code : string;
  detail : string;
  repeats : bool;
}
[@@deriving test_matcher]

type failure = Failure.t = {
  checkpoint_id : string;
  event_index : int;
  event_id : string;
  reason : Failure.reason;
}
[@@deriving test_matcher]

type call = Moved of string | Ran of string [@@deriving show]

let plan_json ?(start = Some {|{"place": "Village", "spot": "inn"}|}) () =
  let start_field =
    match start with Some s -> Printf.sprintf {|"start": %s,|} s | None -> ""
  in
  Printf.sprintf
    {|{"format": "gamepilot-checkpoint/1", "game": "toy", "execution": {},
       "checkpoint": {"id": "cf", "title": "Cat farm", %s
         "metadata": {"postconditions": {"sign": "inn"}},
         "events": [{"id": "greet", "kind": "talk"}, {"id": "sleep", "kind": "rest"}]}}|}
    start_field

let plan ?start () =
  match
    Plan_decode.decode ~source:"toy.plan.json"
      (Yojson.Safe.from_string (plan_json ?start ()))
  with
  | Ok p -> p
  | Error e -> failwith e

let at place spot : Toy_rules.Pose.t = { place; spot }
let inn = at "Village" (Some "inn")
let forest = at "Forest" None

type fake = { game : Game.t; calls : unit -> call list }

let fake ~initial ?pose_matches ?move_to_start () =
  let calls = ref [] and here = ref initial in
  let ran (event : Plan.event) =
    calls := Ran event.id :: !calls;
    Ok ()
  in
  let move =
    Option.map
      (fun f (target : Toy_rules.Pose.t) ->
        calls := Moved (Toy_rules.Pose.to_string target) :: !calls;
        f here target)
      move_to_start
  in
  let game : Game.t =
    {
      run_own = (fun event _ -> ran event);
      run_builtin = ran;
      game_actions = [];
      flag_holds = (fun _ -> false);
      position = (fun () -> !here);
      pose_matches;
      move_to_start = move;
      between_rounds = (fun () -> Ok ());
      save = (fun () -> Ok ());
      reload = (fun () -> Ok ());
      log = ignore;
    }
  in
  { game; calls = (fun () -> List.rev !calls) }

let is_count = equal_to ~printer:string_of_int
let is_calls = equal_to ~printer:[%show: call list]

let is_not_at_start matcher =
  matching
    (function
      | Failure.Not_at_start { declared; observed } -> Some (declared, observed)
      | _ -> None)
    matcher

let is_handler matcher =
  matching (function Failure.Handler c -> Some c | _ -> None) matcher

let move_lands here target =
  here := Some target;
  Ok ()

let move_fails _ _ =
  Error (Engine_run.Failure.cause ~repeats:true "no_route" "path blocked")

let move_drifts here _ =
  here := Some (at "Swamp" None);
  Ok ()

let test_already_at_start _ =
  let f = fake ~initial:(Some inn) ~move_to_start:move_lands () in
  assert_that (Runner.run f.game (plan ()).checkpoint) is_ok;
  assert_that (f.calls ()) (is_calls [ Ran "greet"; Ran "sleep" ])

let test_away_no_mover_fails _ =
  let f = fake ~initial:(Some forest) () in
  let result = Runner.run f.game (plan ()).checkpoint in
  assert_that result
    (is_error_and_holds
       (match_failure
          ~checkpoint_id:(equal_to ~printer:Fun.id "cf")
          ~event_index:(is_count 0)
          ~event_id:(equal_to ~printer:Fun.id "start")
          ~reason:(is_not_at_start (equal_to (inn, Some forest)))));
  assert_that (f.calls ()) (is_calls [])

let test_not_at_start_repeats _ =
  let f = fake ~initial:(Some forest) () in
  assert_that
    (Runner.run f.game (plan ()).checkpoint)
    (is_error_and_holds
       (field Failure.repeats (equal_to ~printer:string_of_bool true)))

let test_away_moves_to_start_and_runs _ =
  let f = fake ~initial:(Some forest) ~move_to_start:move_lands () in
  assert_that (Runner.run f.game (plan ()).checkpoint) is_ok;
  assert_that (f.calls ())
    (is_calls [ Moved "Village/inn"; Ran "greet"; Ran "sleep" ])

let test_move_failure_stops_before_event_1 _ =
  let f = fake ~initial:(Some forest) ~move_to_start:move_fails () in
  let result = Runner.run f.game (plan ()).checkpoint in
  assert_that result
    (is_error_and_holds
       (match_failure
          ~checkpoint_id:(equal_to ~printer:Fun.id "cf")
          ~event_index:(is_count 0)
          ~event_id:(equal_to ~printer:Fun.id "start")
          ~reason:
            (is_handler
               (match_cause
                  ~code:(equal_to ~printer:Fun.id "no_route")
                  ~detail:(equal_to ~printer:Fun.id "path blocked")
                  ~repeats:(equal_to ~printer:string_of_bool true)))));
  assert_that (f.calls ()) (is_calls [ Moved "Village/inn" ])

let test_move_lands_elsewhere_fails _ =
  let f = fake ~initial:(Some forest) ~move_to_start:move_drifts () in
  let result = Runner.run f.game (plan ()).checkpoint in
  assert_that result
    (is_error_and_holds
       (match_failure
          ~checkpoint_id:(equal_to ~printer:Fun.id "cf")
          ~event_index:(is_count 0)
          ~event_id:(equal_to ~printer:Fun.id "start")
          ~reason:(is_not_at_start (equal_to (inn, Some (at "Swamp" None))))));
  assert_that (f.calls ()) (is_calls [ Moved "Village/inn" ])

let test_unknown_position_allowed_by_default _ =
  let f = fake ~initial:None () in
  assert_that (Runner.run f.game (plan ()).checkpoint) is_ok;
  assert_that (f.calls ()) (is_calls [ Ran "greet"; Ran "sleep" ])

let test_unknown_position_rejected_when_required _ =
  let f = fake ~initial:None () in
  let result = Runner.run ~require_start:true f.game (plan ()).checkpoint in
  assert_that result
    (is_error_and_holds
       (match_failure
          ~checkpoint_id:(equal_to ~printer:Fun.id "cf")
          ~event_index:(is_count 0)
          ~event_id:(equal_to ~printer:Fun.id "start")
          ~reason:(is_not_at_start (equal_to (inn, None)))));
  assert_that (f.calls ()) (is_calls [])

let test_partial_run_skips_start_check _ =
  let f = fake ~initial:(Some forest) () in
  let events : Engine_run.Event_range.t = { first = 1; last = None } in
  assert_that (Runner.run ~events f.game (plan ()).checkpoint) is_ok;
  assert_that (f.calls ()) (is_calls [ Ran "sleep" ])

let test_no_start_passes_even_when_required _ =
  let f = fake ~initial:None () in
  let cp = (plan ~start:None ()).checkpoint in
  assert_that (Runner.run ~require_start:true f.game cp) is_ok;
  assert_that (f.calls ()) (is_calls [ Ran "greet"; Ran "sleep" ])

let test_already_at_end_skips_start_check _ =
  let f = fake ~initial:(Some forest) () in
  let p = plan () in
  let observe _ : Toy_rules.Postconditions.reads =
    { gold_now = None; start = None; set = []; in_sight = Some "inn" }
  in
  let end_state = (Option.get p.postconditions, observe) in
  assert_that (Runner.run ~end_state f.game p.checkpoint) is_ok;
  assert_that (f.calls ()) (is_calls [])

let test_custom_pose_matches_triggers_move _ =
  let pose_matches _ obs = obs = forest in
  let move_out here _ =
    here := Some forest;
    Ok ()
  in
  let f = fake ~initial:(Some inn) ~pose_matches ~move_to_start:move_out () in
  assert_that (Runner.run f.game (plan ()).checkpoint) is_ok;
  assert_that (f.calls ())
    (is_calls [ Moved "Village/inn"; Ran "greet"; Ran "sleep" ])

let () =
  run_test_tt_main
    ("start_place"
    >::: [
           "already at start runs events without moving"
           >:: test_already_at_start;
           "away from start with no mover fails before event 1"
           >:: test_away_no_mover_fails;
           "start mismatch repeats so retries stop"
           >:: test_not_at_start_repeats;
           "away from start moves there then runs events"
           >:: test_away_moves_to_start_and_runs;
           "a failing start move stops before event 1"
           >:: test_move_failure_stops_before_event_1;
           "a start move that lands elsewhere fails before event 1"
           >:: test_move_lands_elsewhere_fails;
           "unknown position passes by default"
           >:: test_unknown_position_allowed_by_default;
           "unknown position fails with require_start"
           >:: test_unknown_position_rejected_when_required;
           "a partial run skips the start check"
           >:: test_partial_run_skips_start_check;
           "no start declared passes even with require_start"
           >:: test_no_start_passes_even_when_required;
           "already at end skips the start check"
           >:: test_already_at_end_skips_start_check;
           "custom pose_matches triggers move_to_start"
           >:: test_custom_pose_matches_triggers_move;
         ])
