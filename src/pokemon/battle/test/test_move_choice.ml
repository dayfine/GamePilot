(* Pure move-slot selection ({!Move_choice}) and {!Battle_script.Best_of}
   execution in {!Scripted_battle}.

   [fake_game_steps] stands in for a console battle adapter: it yields
   [Action_menu] events from a queue, records each chosen move slot and switch,
   and answers move attempts from a scripted result list. [scripted_readings]
   stands in for a per-turn effectiveness reader, returning one slot-to-label
   lookup per turn. *)

open OUnit2
open Matchers
open Pokemon_battle
open Pokemon_level_up_fake

type effectiveness = Move_choice.effectiveness =
  | No_effect
  | Not_very_effective
  | Unknown
  | Effective
  | Super_effective
[@@deriving show]

let show_ints = [%show: int list]

let from_assoc pairs slot =
  Option.value ~default:Move_choice.Unknown (List.assoc_opt slot pairs)

let test_rank_order _ =
  let ordered =
    [ No_effect; Not_very_effective; Unknown; Effective; Super_effective ]
  in
  let ranks = List.map Move_choice.rank ordered in
  let sorted = List.sort_uniq Int.compare ranks in
  assert_that ranks (equal_to ~printer:show_ints sorted);
  assert_that (List.length sorted)
    (equal_to ~printer:string_of_int (List.length ordered))

let test_prefers_highest_effectiveness _ =
  let eff =
    from_assoc
      [
        (0, Not_very_effective);
        (1, Effective);
        (2, Super_effective);
        (3, No_effect);
      ]
  in
  assert_that
    (Move_choice.order ~effectiveness:eff [ 0; 1; 2; 3 ])
    (equal_to ~printer:show_ints [ 2; 1; 0; 3 ]);
  assert_that
    (Move_choice.choose ~effectiveness:eff [ 0; 1; 2; 3 ])
    (is_some_and (equal_to ~printer:string_of_int 2))

let test_unknown_between_effective_and_resisted _ =
  let eff =
    from_assoc
      [ (0, Not_very_effective); (1, Unknown); (2, Effective); (3, No_effect) ]
  in
  assert_that
    (Move_choice.order ~effectiveness:eff [ 0; 1; 2; 3 ])
    (equal_to ~printer:show_ints [ 2; 1; 0; 3 ])

let test_preserves_plan_order_on_ties _ =
  let eff =
    from_assoc
      [
        (0, Effective);
        (1, Super_effective);
        (2, Effective);
        (3, Super_effective);
      ]
  in
  assert_that
    (Move_choice.order ~effectiveness:eff [ 3; 0; 1; 2 ])
    (equal_to ~printer:show_ints [ 3; 1; 0; 2 ]);
  assert_that
    (Move_choice.choose ~effectiveness:eff [ 3; 0; 1; 2 ])
    (is_some_and (equal_to ~printer:string_of_int 3))

let test_never_picks_no_effect_when_better_exists _ =
  let eff = from_assoc [ (0, No_effect); (1, Not_very_effective) ] in
  assert_that
    (Move_choice.choose ~effectiveness:eff [ 0; 1 ])
    (is_some_and (equal_to ~printer:string_of_int 1));
  let eff_unknown = from_assoc [ (0, No_effect); (1, Unknown) ] in
  assert_that
    (Move_choice.choose ~effectiveness:eff_unknown [ 0; 1 ])
    (is_some_and (equal_to ~printer:string_of_int 1))

let test_all_no_effect_falls_back_to_plan_order _ =
  let eff _ = Move_choice.No_effect in
  assert_that
    (Move_choice.order ~effectiveness:eff [ 2; 0; 1 ])
    (equal_to ~printer:show_ints [ 2; 0; 1 ]);
  assert_that
    (Move_choice.choose ~effectiveness:eff [ 2; 0; 1 ])
    (is_some_and (equal_to ~printer:string_of_int 2))

let test_unread_falls_back_to_plan_order _ =
  let eff _ = Move_choice.of_option None in
  assert_that
    (Move_choice.order ~effectiveness:eff [ 2; 3; 0; 1 ])
    (equal_to ~printer:show_ints [ 2; 3; 0; 1 ]);
  assert_that
    (Move_choice.of_option (Some Super_effective))
    (equal_to ~printer:show_effectiveness Super_effective)

let test_excluded_and_available_filters _ =
  let eff =
    from_assoc
      [
        (0, Super_effective);
        (1, Effective);
        (2, Not_very_effective);
        (3, No_effect);
      ]
  in
  assert_that
    (Move_choice.choose ~excluded:[ 0 ] ~effectiveness:eff [ 0; 1; 2; 3 ])
    (is_some_and (equal_to ~printer:string_of_int 1));
  assert_that
    (Move_choice.choose ~excluded:[ 0 ]
       ~available:(fun s -> s <> 1)
       ~effectiveness:eff [ 0; 1; 2; 3 ])
    (is_some_and (equal_to ~printer:string_of_int 2));
  assert_that
    (Move_choice.choose ~excluded:[ 0; 1; 2; 3 ] ~effectiveness:eff
       [ 0; 1; 2; 3 ])
    is_none;
  assert_that (Move_choice.choose ~effectiveness:eff []) is_none

let test_effectiveness_evaluated_once_per_eligible_slot _ =
  let calls = ref [] in
  let eff slot =
    calls := slot :: !calls;
    Move_choice.Effective
  in
  ignore
    (Move_choice.order ~excluded:[ 1 ]
       ~available:(fun s -> s <> 3)
       ~effectiveness:eff [ 0; 1; 2; 3 ]);
  assert_that (List.rev !calls) (equal_to ~printer:show_ints [ 0; 2 ])

let test_effectiveness_names _ =
  let names =
    List.map Move_choice.effectiveness_name
      [ No_effect; Not_very_effective; Unknown; Effective; Super_effective ]
  in
  let expected =
    [
      "no effect";
      "not very effective";
      "unknown";
      "effective";
      "super effective";
    ]
  in
  assert_that names (equal_to ~printer:[%show: string list] expected)

type action = Move of int | Switch of int [@@deriving show]

let fake_game_steps ?(moves = []) events actions : unit Battle.game_steps =
  let events = Queue.of_seq (List.to_seq events) in
  let moves = Queue.of_seq (List.to_seq moves) in
  let level_up_game = Level_up_fake.game [] in
  let take q ~default = Option.value (Queue.take_opt q) ~default in
  {
    next_event = (fun ~timeout_ms:_ -> take events ~default:Battle.Timed_out);
    use_move =
      (fun ~slot ~target:_ ~expect:_ ->
        actions := Move slot :: !actions;
        take moves ~default:Battle.Chosen);
    switch_to =
      (fun ~slot ->
        actions := Switch slot :: !actions;
        true);
    send_in = (fun ~slot:_ -> true);
    run = (fun () -> ());
    use_item = (fun _ -> true);
    level_up = Level_up_fake.fake_game_steps level_up_game;
    answer_use_next = (fun _ -> ());
    active_hp_low = (fun () -> false);
    choose_slots = (fun () -> None);
  }

let scripted_readings tables =
  let q = Queue.of_seq (List.to_seq tables) in
  let reads = ref 0 in
  let read () =
    incr reads;
    from_assoc (Option.value ~default:[] (Queue.take_opt q))
  in
  (read, reads)

let is_over = function Scripted_battle.Over _ -> true | Failed _ -> false

let best_of_script ?(backups = []) slots =
  Battle_script.make (Best_of { slots; target = Default; backups })

let test_best_of_picks_best_and_rereads_per_turn _ =
  let actions = ref [] in
  let read, reads =
    scripted_readings
      [
        [ (0, Not_very_effective); (1, Super_effective); (2, Effective) ];
        [ (0, Super_effective); (1, No_effect); (2, Effective) ];
      ]
  in
  let steps =
    fake_game_steps [ Action_menu; Action_menu; Battle_over ] actions
  in
  let outcome =
    Scripted_battle.run ~read_effectiveness:read steps
      (best_of_script [ 0; 1; 2 ])
  in
  assert_that (is_over outcome) (equal_to ~printer:string_of_bool true);
  assert_that !reads (equal_to ~printer:string_of_int 2);
  assert_that (List.rev !actions)
    (equal_to ~printer:[%show: action list] [ Move 1; Move 0 ])

let test_best_of_default_reader_keeps_plan_order _ =
  let actions = ref [] in
  let steps = fake_game_steps [ Action_menu; Battle_over ] actions in
  let outcome = Scripted_battle.run steps (best_of_script [ 2; 0; 1 ]) in
  assert_that (is_over outcome) (equal_to ~printer:string_of_bool true);
  assert_that (List.rev !actions)
    (equal_to ~printer:[%show: action list] [ Move 2 ])

let test_best_of_skips_refused_and_switches_to_backup _ =
  let actions = ref [] in
  let read, reads =
    scripted_readings
      [
        [ (0, Effective); (1, Super_effective) ];
        [ (0, Effective); (1, Super_effective) ];
        [ (0, Not_very_effective); (1, Super_effective) ];
      ]
  in
  let script =
    best_of_script ~backups:[ { slot = 2; move_slots = [ 0; 1 ] } ] [ 0; 1 ]
  in
  let steps =
    fake_game_steps
      ~moves:[ Refused; Refused; Chosen ]
      [ Action_menu; Action_menu; Action_menu; Action_menu; Battle_over ]
      actions
  in
  let outcome = Scripted_battle.run ~read_effectiveness:read steps script in
  assert_that (is_over outcome) (equal_to ~printer:string_of_bool true);
  assert_that !reads (equal_to ~printer:string_of_int 3);
  assert_that (List.rev !actions)
    (equal_to ~printer:[%show: action list]
       [ Move 1; Move 0; Switch 2; Move 1 ])

let test_best_of_fails_when_all_refused_without_backup _ =
  let actions = ref [] in
  let steps =
    fake_game_steps ~moves:[ Refused ] [ Action_menu; Action_menu ] actions
  in
  let outcome = Scripted_battle.run steps (best_of_script [ 0 ]) in
  assert_that (is_over outcome) (equal_to ~printer:string_of_bool false)

let () =
  run_test_tt_main
    ("Move_choice and Best_of"
    >::: [
           "rank is strictly ascending" >:: test_rank_order;
           "prefers highest effectiveness"
           >:: test_prefers_highest_effectiveness;
           "unknown ranks between effective and resisted"
           >:: test_unknown_between_effective_and_resisted;
           "preserves plan order on ties" >:: test_preserves_plan_order_on_ties;
           "never picks no effect when a better move exists"
           >:: test_never_picks_no_effect_when_better_exists;
           "all no effect falls back to plan order"
           >:: test_all_no_effect_falls_back_to_plan_order;
           "unread falls back to plan order"
           >:: test_unread_falls_back_to_plan_order;
           "excluded and available filters"
           >:: test_excluded_and_available_filters;
           "effectiveness evaluated once per eligible slot"
           >:: test_effectiveness_evaluated_once_per_eligible_slot;
           "effectiveness names" >:: test_effectiveness_names;
           "Best_of picks best and re-reads per turn"
           >:: test_best_of_picks_best_and_rereads_per_turn;
           "Best_of default reader keeps plan order"
           >:: test_best_of_default_reader_keeps_plan_order;
           "Best_of skips refused and switches to backup"
           >:: test_best_of_skips_refused_and_switches_to_backup;
           "Best_of fails when all slots refused without backup"
           >:: test_best_of_fails_when_all_refused_without_backup;
         ])
