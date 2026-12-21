(* Unit tests for [frlg.link_trade]: pure trade-schedule planning (straight
   swaps, cyclic k+1 touch-trades, round-trip pairs, and invalid-option
   rejection) and 2-console coordinated execution over fake Cable Club
   [game_steps] records using real [Multi_console.run_parallel], [Barrier],
   [Scope], and [Coord_log]. *)

open OUnit2
open Matchers
module TP = Frlg_link_trade.Trade_plan
module LT = Frlg_link_trade.Link_trade
module Coord_log = Multi_console.Coord_log

(* Stand-in for two 6-slot parties at the Cable Club Trade Table: swaps each
   planned (left_slot, right_slot) pair and appends "'" to any "P*" trade
   evolution arriving on the right console. *)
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
  assert_that
    (TP.of_raw_options [ ("pairs", "1:1,2:4") ])
    (is_ok_and_holds
       (all_of
          [
            field (fun (p : TP.t) -> p.mode) (equal_to TP.Straight);
            field (fun (p : TP.t) -> p.allow_evolution) (equal_to true);
            field
              (fun (p : TP.t) -> p.steps)
              (equal_to
                 [
                   { TP.left_slot = 1; right_slot = 1 };
                   { left_slot = 2; right_slot = 4 };
                 ]);
          ]));
  assert_that
    (TP.of_raw_options [ ("pairs", "3:6"); ("allow_evolution", "false") ])
    (is_ok_and_holds
       (field (fun (p : TP.t) -> p.allow_evolution) (equal_to false)))

let check_cyclic_case ~slots ~receiver_slot =
  let k = List.length slots in
  let slots_csv = String.concat "," (List.map string_of_int slots) in
  assert_that
    (TP.of_raw_options
       [
         ("touch_trade", "true");
         ("slots", slots_csv);
         ("receiver_slot", string_of_int receiver_slot);
       ])
    (is_ok_and_holds (fun (plan : TP.t) ->
         assert_that plan.mode (equal_to TP.Cyclic_touch_trade);
         assert_that plan.steps (size_is (k + 1));
         let left_init = Array.init 6 (fun i -> Printf.sprintf "L%d" (i + 1)) in
         List.iter (fun s -> left_init.(s - 1) <- Printf.sprintf "P%d" s) slots;
         let right_init =
           Array.init 6 (fun i -> Printf.sprintf "R%d" (i + 1))
         in
         right_init.(receiver_slot - 1) <- "FODDER";
         let left_end, right_end, evolved =
           simulate_trades ~left_init ~right_init plan.steps
         in
         let expected_evolved =
           List.map (fun s -> Printf.sprintf "P%d'" s) slots
         in
         assert_that evolved (equal_to expected_evolved);
         assert_that right_end.(receiver_slot - 1) (equal_to "FODDER");
         let returned =
           Array.to_list left_end
           |> List.filter (String.starts_with ~prefix:"P")
         in
         assert_that returned
           (unordered_elements_are (List.map equal_to expected_evolved))))

let test_cyclic_touch_trade_schedules _ =
  check_cyclic_case ~slots:[ 1 ] ~receiver_slot:1;
  check_cyclic_case ~slots:[ 2; 4; 6 ] ~receiver_slot:3;
  check_cyclic_case ~slots:[ 1; 2; 3; 4; 5 ] ~receiver_slot:1

let test_touch_trade_explicit_pairs _ =
  assert_that
    (TP.of_raw_options [ ("touch_trade", "true"); ("pairs", "1:1,2:2") ])
    (is_ok_and_holds (fun (disjoint : TP.t) ->
         assert_that disjoint.mode (equal_to TP.Round_trip_pairs);
         assert_that disjoint.steps (size_is 4);
         let left_init = [| "P1"; "P2"; "L3"; "L4"; "L5"; "L6" |] in
         let right_init = [| "R1"; "R2"; "R3"; "R4"; "R5"; "R6" |] in
         let left_end, right_end, _ =
           simulate_trades ~left_init ~right_init disjoint.steps
         in
         assert_that left_end.(0) (equal_to "P1'");
         assert_that left_end.(1) (equal_to "P2'");
         assert_that right_end.(0) (equal_to "R1");
         assert_that right_end.(1) (equal_to "R2")));
  assert_that
    (TP.of_raw_options [ ("touch_trade", "true"); ("pairs", "1:1,2:1,3:1") ])
    (is_ok_and_holds
       (all_of
          [
            field (fun (p : TP.t) -> p.mode) (equal_to TP.Cyclic_touch_trade);
            field (fun (p : TP.t) -> p.steps) (size_is 4);
          ]))

let assert_plan_error raw substr =
  assert_that (TP.of_raw_options raw)
    (is_error_and_holds (contains_substring substr))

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
  assert_that (TP.straight []) is_error;
  assert_that (TP.cyclic_touch_trade ~slots:[] ~receiver_slot:1 ()) is_error

let release_phases entries =
  List.filter_map
    (fun (e : Coord_log.entry) ->
      match e.event with
      | Coord_log.Barrier_release { phase; round; _ } -> Some (phase, round)
      | _ -> None)
    entries

let cancel_events entries =
  List.filter
    (fun (e : Coord_log.entry) ->
      match e.event with Coord_log.Scope_cancel _ -> true | _ -> false)
    entries

(* Fake [game_steps] for an asymmetric 5-Pokemon cyclic touch-trade: [left_steps]
   returns immediately from trade wait while counting lease renewals and
   checking it never starts round N+1 before [right_steps] finishes evolving in
   round N; [right_steps] delays on rounds 1..5 to model trade evolutions. *)
let make_asymmetric_fake_steps ~mutex ~right_finished_round ~left_raced_ahead
    ~left_leases ~left_slots_picked ~right_slots_picked =
  let left_round = ref 0 in
  let right_round = ref 0 in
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
      leave_trade_center = (fun () -> Ok ());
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
      leave_trade_center = (fun () -> Ok ());
      renew_lease = (fun () -> ());
    }
  in
  (left_steps, right_steps)

let test_five_pokemon_cyclic_with_asymmetric_evolution _ =
  assert_that
    (TP.of_raw_options
       [
         ("touch_trade", "true"); ("slots", "1,2,3,4,5"); ("receiver_slot", "1");
       ])
    (is_ok_and_holds (fun plan ->
         let log = Coord_log.create_memory () in
         let mutex = Mutex.create () in
         let right_finished_round = ref 0 in
         let left_raced_ahead = ref false in
         let left_leases = Atomic.make 0 in
         let left_slots_picked = ref [] in
         let right_slots_picked = ref [] in
         let left_steps, right_steps =
           make_asymmetric_fake_steps ~mutex ~right_finished_round
             ~left_raced_ahead ~left_leases ~left_slots_picked
             ~right_slots_picked
         in
         let timeouts =
           { LT.desk_s = 2.0; offer_s = 2.0; trade_s = 5.0; exit_s = 2.0 }
         in
         assert_that
           (LT.run ~log ~timeouts ~lease_interval_s:0.01 ~left:left_steps
              ~right:right_steps plan)
           (is_ok_and_holds
              (all_of
                 [
                   field
                     (fun (s : LT.summary) -> s.trades_completed)
                     (equal_to ~printer:string_of_int 6);
                   field
                     (fun (s : LT.summary) -> s.left_evolutions)
                     (equal_to ~printer:string_of_int 0);
                   field
                     (fun (s : LT.summary) -> s.right_evolutions)
                     (equal_to ~printer:string_of_int 5);
                 ]));
         assert_that !left_raced_ahead (equal_to false);
         assert_that (Atomic.get left_leases) (ge (module Int_ord) 1);
         assert_that
           (List.rev !left_slots_picked)
           (equal_to [ 1; 2; 3; 4; 5; 1 ]);
         assert_that
           (List.rev !right_slots_picked)
           (equal_to [ 1; 1; 1; 1; 1; 1 ]);
         let expected_releases =
           [ ("desk_ready", 0); ("seated", 0) ]
           @ List.concat_map
               (fun r ->
                 [
                   ("offer_selected", r);
                   ("trade_confirmed", r);
                   ("trade_done", r);
                 ])
               [ 0; 1; 2; 3; 4; 5 ]
           @ [ ("done", 0) ]
         in
         assert_that
           (release_phases (Coord_log.entries log))
           (equal_to expected_releases)))

(* Fake [game_steps] for link-drop testing: [left_steps] proceeds normally while
   [right_steps] returns a disconnect error on round 2 so [Fail_fast] must
   cancel [left_steps] at the barrier without hanging. *)
let make_failing_fake_steps ~left_trades_started =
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
      leave_trade_center = (fun () -> Ok ());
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
      leave_trade_center = (fun () -> Ok ());
      renew_lease = (fun () -> ());
    }
  in
  (left_steps, right_steps)

let test_failure_cancels_sibling_cleanly _ =
  assert_that
    (TP.of_raw_options [ ("pairs", "1:1,2:2,3:3") ])
    (is_ok_and_holds (fun plan ->
         let log = Coord_log.create_memory () in
         let left_trades_started = Atomic.make 0 in
         let left_steps, right_steps =
           make_failing_fake_steps ~left_trades_started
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
         assert_that outcome
           (is_error_and_holds (contains_substring "link cable disconnected"));
         assert_that elapsed (lt (module Float_ord) 1.5);
         assert_that
           (Atomic.get left_trades_started)
           (equal_to ~printer:string_of_int 2);
         assert_that (cancel_events (Coord_log.entries log)) (not_ is_empty)))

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
