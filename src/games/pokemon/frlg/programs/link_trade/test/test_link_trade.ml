open OUnit2
open Matchers
module TP = Frlg_link_trade.Trade_plan
module LT = Frlg_link_trade.Link_trade
module Coord_log = Multi_console.Coord_log

let unwrap_ok = function
  | Ok v -> v
  | Error msg -> assert_failure ("unexpected Error: " ^ msg)

let simulate_trades ~left_init ~right_init (steps : TP.pair list) =
  let left = Array.copy left_init in
  let right = Array.copy right_init in
  let evolved_on_right = ref [] in
  List.iter
    (fun (p : TP.pair) ->
      let li = p.left_slot - 1 in
      let ri = p.right_slot - 1 in
      let from_left = left.(li) in
      let from_right = right.(ri) in
      let arrived_right =
        if String.starts_with ~prefix:"P" from_left then (
          let evolved = from_left ^ "'" in
          evolved_on_right := evolved :: !evolved_on_right;
          evolved)
        else from_left
      in
      left.(li) <- from_right;
      right.(ri) <- arrived_right)
    steps;
  (left, right, List.rev !evolved_on_right)

let test_straight_pairs _ =
  let plan = unwrap_ok (TP.of_raw_options [ ("pairs", "1:1,2:4") ]) in
  assert_that plan.mode (equal_to TP.Straight);
  assert_that plan.allow_evolution (equal_to true);
  assert_that plan.steps
    (equal_to
       [
         { TP.left_slot = 1; right_slot = 1 }; { left_slot = 2; right_slot = 4 };
       ]);
  let plan_no_evo =
    unwrap_ok
      (TP.of_raw_options [ ("pairs", "3:6"); ("allow_evolution", "false") ])
  in
  assert_that plan_no_evo.allow_evolution (equal_to false)

let check_cyclic_case ~slots ~receiver_slot =
  let k = List.length slots in
  let slots_csv = String.concat "," (List.map string_of_int slots) in
  let plan =
    unwrap_ok
      (TP.of_raw_options
         [
           ("touch_trade", "true");
           ("slots", slots_csv);
           ("receiver_slot", string_of_int receiver_slot);
         ])
  in
  assert_that plan.mode (equal_to TP.Cyclic_touch_trade);
  assert_that (List.length plan.steps) (equal_to ~printer:string_of_int (k + 1));
  let left_init = Array.init 6 (fun i -> Printf.sprintf "L%d" (i + 1)) in
  List.iter (fun s -> left_init.(s - 1) <- Printf.sprintf "P%d" s) slots;
  let right_init = Array.init 6 (fun i -> Printf.sprintf "R%d" (i + 1)) in
  right_init.(receiver_slot - 1) <- "FODDER";
  let left_end, right_end, evolved =
    simulate_trades ~left_init ~right_init plan.steps
  in
  let expected_evolved = List.map (fun s -> Printf.sprintf "P%d'" s) slots in
  assert_that evolved (equal_to expected_evolved);
  assert_that right_end.(receiver_slot - 1) (equal_to "FODDER");
  let left_list = Array.to_list left_end in
  List.iter
    (fun mon ->
      assert_bool
        (Printf.sprintf "%s should have returned to left party" mon)
        (List.mem mon left_list))
    expected_evolved

let test_cyclic_touch_trade_schedules _ =
  check_cyclic_case ~slots:[ 1 ] ~receiver_slot:1;
  check_cyclic_case ~slots:[ 2; 4; 6 ] ~receiver_slot:3;
  check_cyclic_case ~slots:[ 1; 2; 3; 4; 5 ] ~receiver_slot:1

let test_touch_trade_explicit_pairs _ =
  let disjoint =
    unwrap_ok
      (TP.of_raw_options [ ("touch_trade", "true"); ("pairs", "1:1,2:2") ])
  in
  assert_that disjoint.mode (equal_to TP.Round_trip_pairs);
  assert_that (List.length disjoint.steps) (equal_to ~printer:string_of_int 4);
  let left_init = [| "P1"; "P2"; "L3"; "L4"; "L5"; "L6" |] in
  let right_init = [| "R1"; "R2"; "R3"; "R4"; "R5"; "R6" |] in
  let left_end, right_end, _ =
    simulate_trades ~left_init ~right_init disjoint.steps
  in
  assert_that left_end.(0) (equal_to "P1'");
  assert_that left_end.(1) (equal_to "P2'");
  assert_that right_end.(0) (equal_to "R1");
  assert_that right_end.(1) (equal_to "R2");
  let single_receiver =
    unwrap_ok
      (TP.of_raw_options [ ("touch_trade", "true"); ("pairs", "1:1,2:1,3:1") ])
  in
  assert_that single_receiver.mode (equal_to TP.Cyclic_touch_trade);
  assert_that
    (List.length single_receiver.steps)
    (equal_to ~printer:string_of_int 4)

let assert_plan_error raw substr =
  match TP.of_raw_options raw with
  | Ok _ -> assert_failure ("expected Error containing " ^ substr)
  | Error msg -> assert_that msg (contains_substring substr)

let test_invalid_options _ =
  assert_plan_error [] "specify pairs";
  assert_plan_error
    [ ("pairs", "1:1"); ("slots", "1,2"); ("touch_trade", "true") ]
    "not both";
  assert_plan_error [ ("slots", "1,2") ] "requires touch_trade=true";
  assert_plan_error [ ("pairs", "0:1") ] "out of range";
  assert_plan_error [ ("pairs", "1:7") ] "out of range";
  assert_plan_error [ ("pairs", "1-2") ] "invalid pair";
  assert_plan_error
    [ ("touch_trade", "true"); ("slots", "1,2,1") ]
    "duplicate slot";
  assert_plan_error [ ("touch_trade", "true"); ("slots", "1,7") ] "out of range";
  assert_plan_error
    [ ("touch_trade", "true"); ("slots", "1,2"); ("receiver_slot", "7") ]
    "receiver_slot";
  assert_plan_error [ ("touch_trade", "true"); ("pairs", "1:1,1:2") ] "disjoint";
  assert_bool "direct empty straight rejected"
    (Result.is_error (TP.straight []));
  assert_bool "direct empty cyclic rejected"
    (Result.is_error (TP.cyclic_touch_trade ~slots:[] ~receiver_slot:1 ()))

let release_phases entries =
  List.filter_map
    (fun (e : Coord_log.entry) ->
      match e.event with
      | Coord_log.Barrier_release { phase; round; _ } -> Some (phase, round)
      | _ -> None)
    entries

let test_five_pokemon_cyclic_with_asymmetric_evolution _ =
  let plan =
    unwrap_ok
      (TP.of_raw_options
         [
           ("touch_trade", "true");
           ("slots", "1,2,3,4,5");
           ("receiver_slot", "1");
         ])
  in
  let log = Coord_log.create_memory () in
  let mutex = Mutex.create () in
  let right_finished_round = ref 0 in
  let left_raced_ahead = ref false in
  let left_round = ref 0 in
  let right_round = ref 0 in
  let left_leases = Atomic.make 0 in
  let left_slots_picked = ref [] in
  let right_slots_picked = ref [] in
  let left_steps : LT.game_steps =
    {
      enter_desk = (fun () -> Ok ());
      seat_at_table = (fun () -> Ok ());
      select_party_slot =
        (fun s ->
          Mutex.protect mutex (fun () ->
              if !left_round > !right_finished_round then
                left_raced_ahead := true;
              incr left_round;
              left_slots_picked := s :: !left_slots_picked);
          Ok ());
      confirm_trade = (fun () -> Ok ());
      wait_trade_and_evolution = (fun ~allow_evolution:_ -> Ok false);
      exit_trade_table = (fun () -> Ok ());
      renew_lease = (fun () -> ignore (Atomic.fetch_and_add left_leases 1));
    }
  in
  let right_steps : LT.game_steps =
    {
      enter_desk = (fun () -> Ok ());
      seat_at_table = (fun () -> Ok ());
      select_party_slot =
        (fun s ->
          Mutex.protect mutex (fun () ->
              incr right_round;
              right_slots_picked := s :: !right_slots_picked);
          Ok ());
      confirm_trade = (fun () -> Ok ());
      wait_trade_and_evolution =
        (fun ~allow_evolution ->
          let r = Mutex.protect mutex (fun () -> !right_round) in
          let evolves = allow_evolution && r <= 5 in
          if evolves then Thread.delay 0.03;
          Mutex.protect mutex (fun () -> right_finished_round := r);
          Ok evolves);
      exit_trade_table = (fun () -> Ok ());
      renew_lease = (fun () -> ());
    }
  in
  let timeouts =
    { LT.desk_s = 2.0; offer_s = 2.0; trade_s = 5.0; exit_s = 2.0 }
  in
  let summary =
    unwrap_ok
      (LT.run ~log ~timeouts ~lease_interval_s:0.01 ~left:left_steps
         ~right:right_steps plan)
  in
  assert_that summary.trades_completed (equal_to ~printer:string_of_int 6);
  assert_that summary.left_evolutions (equal_to ~printer:string_of_int 0);
  assert_that summary.right_evolutions (equal_to ~printer:string_of_int 5);
  assert_bool "left must never race ahead of right's evolution"
    (not !left_raced_ahead);
  assert_bool "left should renew lease while waiting on right's evolutions"
    (Atomic.get left_leases >= 1);
  assert_that (List.rev !left_slots_picked) (equal_to [ 1; 2; 3; 4; 5; 1 ]);
  assert_that (List.rev !right_slots_picked) (equal_to [ 1; 1; 1; 1; 1; 1 ]);
  let expected_releases =
    [ ("desk_ready", 0); ("seated", 0) ]
    @ List.concat_map
        (fun r ->
          [ ("offer_selected", r); ("trade_confirmed", r); ("trade_done", r) ])
        [ 0; 1; 2; 3; 4; 5 ]
    @ [ ("done", 0) ]
  in
  assert_that
    (release_phases (Coord_log.entries log))
    (equal_to expected_releases)

let test_failure_cancels_sibling_cleanly _ =
  let plan = unwrap_ok (TP.of_raw_options [ ("pairs", "1:1,2:2,3:3") ]) in
  let log = Coord_log.create_memory () in
  let left_trades_started = Atomic.make 0 in
  let right_round = Atomic.make 0 in
  let left_steps : LT.game_steps =
    {
      enter_desk = (fun () -> Ok ());
      seat_at_table = (fun () -> Ok ());
      select_party_slot =
        (fun _ ->
          ignore (Atomic.fetch_and_add left_trades_started 1);
          Ok ());
      confirm_trade = (fun () -> Ok ());
      wait_trade_and_evolution = (fun ~allow_evolution:_ -> Ok false);
      exit_trade_table = (fun () -> Ok ());
      renew_lease = (fun () -> ());
    }
  in
  let right_steps : LT.game_steps =
    {
      enter_desk = (fun () -> Ok ());
      seat_at_table = (fun () -> Ok ());
      select_party_slot =
        (fun _ ->
          let r = Atomic.fetch_and_add right_round 1 + 1 in
          if r = 2 then (
            Thread.delay 0.02;
            Error "link cable disconnected")
          else Ok ());
      confirm_trade = (fun () -> Ok ());
      wait_trade_and_evolution = (fun ~allow_evolution:_ -> Ok false);
      exit_trade_table = (fun () -> Ok ());
      renew_lease = (fun () -> ());
    }
  in
  let timeouts =
    { LT.desk_s = 5.0; offer_s = 5.0; trade_s = 5.0; exit_s = 5.0 }
  in
  let started = Unix.gettimeofday () in
  let outcome =
    LT.run ~log ~timeouts ~lease_interval_s:0.01 ~left:left_steps
      ~right:right_steps plan
  in
  let elapsed = Unix.gettimeofday () -. started in
  (match outcome with
  | Ok _ -> assert_failure "expected Fail_fast error"
  | Error msg -> assert_that msg (contains_substring "link cable disconnected"));
  assert_bool
    (Printf.sprintf "Fail_fast should abort quickly, took %.3fs" elapsed)
    (elapsed < 1.5);
  assert_that
    (Atomic.get left_trades_started)
    (equal_to ~printer:string_of_int 2);
  let has_cancel =
    List.exists
      (fun (e : Coord_log.entry) ->
        match e.event with Coord_log.Scope_cancel _ -> true | _ -> false)
      (Coord_log.entries log)
  in
  assert_bool "Coord_log should record Scope_cancel" has_cancel

let suite =
  "frlg.link_trade"
  >::: [
         "straight_pairs" >:: test_straight_pairs;
         "cyclic_touch_trade_schedules" >:: test_cyclic_touch_trade_schedules;
         "touch_trade_explicit_pairs" >:: test_touch_trade_explicit_pairs;
         "invalid_options" >:: test_invalid_options;
         "five_pokemon_cyclic_with_asymmetric_evolution"
         >:: test_five_pokemon_cyclic_with_asymmetric_evolution;
         "failure_cancels_sibling_cleanly"
         >:: test_failure_cancels_sibling_cleanly;
       ]

let () = run_test_tt_main suite
