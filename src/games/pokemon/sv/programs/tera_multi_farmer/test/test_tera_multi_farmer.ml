(* Unit tests for Sv_tera_multi_farmer (Tera_config and Tera_multi_farmer).
   Fake host_game_steps and joiner_game_steps stand in for live Switch SV Tera
   Raid readers and actions (den interaction, link code OCR, Poke Portal code
   entry, raid battle turns, and post-battle catch/reset flows). *)

open OUnit2
open Matchers
module Cfg = Sv_tera_multi_farmer.Tera_config
module Farmer = Sv_tera_multi_farmer.Tera_multi_farmer
module Log = Multi_console.Coord_log
module Scope = Multi_console.Scope

type battle_outcome = Farmer.battle_outcome = Won | Lost [@@deriving show]

type battle_action = Farmer.battle_action =
  | Attack of int
  | Cheer
  | Terastallize of int
[@@deriving show]

type round_summary = Farmer.round_summary = {
  round : int;
  link_code : string;
  host_outcome : battle_outcome;
  joiner_outcomes : (string * battle_outcome) list;
}
[@@deriving show]

let unwrap_ok = function
  | Ok v -> v
  | Error e -> failwith ("expected Ok, got Error: " ^ e)

let test_config_defaults_and_catch_role _ =
  let c = Cfg.default in
  assert_that c.rounds (equal_to ~printer:string_of_int 0);
  assert_that c.host_resets (equal_to ~printer:string_of_bool true);
  assert_that c.catch is_none;
  assert_that c.ball (equal_to ~printer:Fun.id "poke");
  assert_that c.move_slot (equal_to ~printer:string_of_int 1);
  assert_that c.cheer_turn is_none;
  assert_that (Cfg.catch_for_role c Host) (equal_to false);
  assert_that (Cfg.catch_for_role c Joiner) (equal_to true);
  let no_reset = unwrap_ok (Cfg.make ~host_resets:false ()) in
  assert_that (Cfg.catch_for_role no_reset Host) (equal_to true);
  let explicit = unwrap_ok (Cfg.make ~host_resets:true ~catch:true ()) in
  assert_that (Cfg.catch_for_role explicit Host) (equal_to true);
  let no_catch = unwrap_ok (Cfg.make ~catch:false ()) in
  assert_that (Cfg.catch_for_role no_catch Joiner) (equal_to false)

let test_config_parse_and_validate _ =
  let custom =
    unwrap_ok
      (Cfg.of_pairs
         [
           ("rounds", "3");
           ("host_resets", "false");
           ("catch", "true");
           ("ball", "premier");
           ("move_slot", "2");
           ("cheer_turn", "1");
         ])
  in
  assert_that custom.rounds (equal_to ~printer:string_of_int 3);
  assert_that custom.host_resets (equal_to false);
  assert_that custom.catch (is_some_and (equal_to true));
  assert_that custom.ball (equal_to ~printer:Fun.id "premier");
  assert_that custom.move_slot (equal_to ~printer:string_of_int 2);
  assert_that custom.cheer_turn (is_some_and (equal_to 1));
  assert_that (Cfg.make ~move_slot:0 ())
    (is_error_and_holds (contains_substring "move_slot"));
  assert_that (Cfg.make ~move_slot:5 ())
    (is_error_and_holds (contains_substring "move_slot"));
  assert_that (Cfg.make ~rounds:(-1) ())
    (is_error_and_holds (contains_substring "rounds"));
  assert_that (Cfg.make ~ball:"   " ())
    (is_error_and_holds (contains_substring "ball"));
  assert_that
    (Cfg.make ~cheer_turn:0 ())
    (is_error_and_holds (contains_substring "cheer_turn"));
  assert_that
    (Cfg.of_pairs [ ("unknown_key", "1") ])
    (is_error_and_holds (contains_substring "unknown option"));
  assert_that
    (Cfg.of_pairs [ ("rounds", "1"); ("rounds", "2") ])
    (is_error_and_holds (contains_substring "duplicate option"))

let test_raid_battle_loop _ =
  let scope = Scope.create () in
  let config = unwrap_ok (Cfg.make ~move_slot:3 ~cheer_turn:2 ()) in
  let turns =
    ref
      [
        Farmer.Ongoing { tera_ready = false };
        Farmer.Ongoing { tera_ready = true };
        Farmer.Ongoing { tera_ready = true };
        Farmer.Ongoing { tera_ready = true };
        Farmer.Finished Won;
      ]
  in
  let actions = ref [] in
  let read_turn () =
    match !turns with
    | [] -> Error "unexpected extra turn"
    | t :: rest ->
        turns := rest;
        Ok t
  in
  let act a =
    actions := a :: !actions;
    Ok ()
  in
  let result = Farmer.run_raid_battle ~scope ~config ~read_turn ~act in
  assert_that result
    (is_ok_and_holds (equal_to ~printer:show_battle_outcome Won));
  assert_that (List.rev !actions)
    (equal_to ~printer:[%show: battle_action list]
       [ Attack 3; Cheer; Terastallize 3; Attack 3 ])

type host_trace = {
  mutable opened : int;
  mutable started : int;
  mutable post_calls : (battle_outcome * bool * bool * string) list;
}

type joiner_trace = {
  mutable received_codes : string list;
  mutable readied : int;
  mutable actions : battle_action list;
  mutable post_calls : (battle_outcome * bool * string) list;
}

let make_fake_host ~codes ~turns_per_round ~outcome =
  let trace = { opened = 0; started = 0; post_calls = [] } in
  let remaining_codes = ref codes in
  let turn_counter = ref 0 in
  let steps : Farmer.host_game_steps =
    {
      open_den_and_read_code =
        (fun () ->
          trace.opened <- trace.opened + 1;
          turn_counter := 0;
          match !remaining_codes with
          | c :: rest ->
              remaining_codes := rest;
              Ok c
          | [] -> Error "no more codes");
      start_raid =
        (fun () ->
          trace.started <- trace.started + 1;
          Ok ());
      read_battle_turn =
        (fun () ->
          if !turn_counter < turns_per_round then (
            incr turn_counter;
            Ok (Ongoing { tera_ready = !turn_counter = turns_per_round }))
          else Ok (Finished outcome));
      perform_battle_action = (fun _ -> Ok ());
      finish_post_battle =
        (fun ~outcome ~reset ~catch ~ball ->
          trace.post_calls <- (outcome, reset, catch, ball) :: trace.post_calls;
          Ok ());
    }
  in
  (trace, steps)

let make_fake_joiner ~turns_per_round ~outcome =
  let trace =
    { received_codes = []; readied = 0; actions = []; post_calls = [] }
  in
  let turn_counter = ref 0 in
  let steps : Farmer.joiner_game_steps =
    {
      open_portal_and_join =
        (fun ~code ->
          trace.received_codes <- trace.received_codes @ [ code ];
          turn_counter := 0;
          Ok ());
      ready_up =
        (fun () ->
          trace.readied <- trace.readied + 1;
          Ok ());
      read_battle_turn =
        (fun () ->
          if !turn_counter < turns_per_round then (
            incr turn_counter;
            Ok (Ongoing { tera_ready = false }))
          else Ok (Finished outcome));
      perform_battle_action =
        (fun a ->
          trace.actions <- trace.actions @ [ a ];
          Ok ());
      finish_post_battle =
        (fun ~outcome ~catch ~ball ->
          trace.post_calls <- trace.post_calls @ [ (outcome, catch, ball) ];
          Ok ());
    }
  in
  (trace, steps)

let test_two_console_multi_round_and_coord_log _ =
  let log = Log.create_memory () in
  let host_config = unwrap_ok (Cfg.make ~rounds:2 ~host_resets:true ()) in
  let joiner_config = unwrap_ok (Cfg.make ~ball:"premier" ~move_slot:2 ()) in
  let host_trace, host_steps =
    make_fake_host ~codes:[ "RAID01"; "RAID02" ] ~turns_per_round:2 ~outcome:Won
  in
  let joiner_trace, joiner_steps =
    make_fake_joiner ~turns_per_round:2 ~outcome:Won
  in
  let joiner : Farmer.joiner =
    { slot = "joiner_1"; config = joiner_config; steps = joiner_steps }
  in
  let summary =
    unwrap_ok
      (Farmer.run ~log ~phase_timeout_s:5.0 ~host_config ~host_steps
         ~joiners:[ joiner ] ())
  in
  assert_that summary.rounds_completed (equal_to ~printer:string_of_int 2);
  assert_that summary.wins (equal_to ~printer:string_of_int 2);
  assert_that summary.losses (equal_to ~printer:string_of_int 0);
  assert_that summary.rounds
    (equal_to ~printer:[%show: round_summary list]
       [
         {
           round = 1;
           link_code = "RAID01";
           host_outcome = Won;
           joiner_outcomes = [ ("joiner_1", Won) ];
         };
         {
           round = 2;
           link_code = "RAID02";
           host_outcome = Won;
           joiner_outcomes = [ ("joiner_1", Won) ];
         };
       ]);
  assert_that joiner_trace.received_codes (equal_to [ "RAID01"; "RAID02" ]);
  assert_that host_trace.opened (equal_to ~printer:string_of_int 2);
  assert_that host_trace.started (equal_to ~printer:string_of_int 2);
  assert_that
    (List.rev host_trace.post_calls)
    (equal_to [ (Won, true, false, "poke"); (Won, true, false, "poke") ]);
  assert_that joiner_trace.post_calls
    (equal_to [ (Won, true, "premier"); (Won, true, "premier") ]);
  let entries = Log.entries log in
  let ivar_values =
    List.filter_map
      (fun (e : Log.entry) ->
        match e.event with
        | Log.Ivar_fill { value = Some v; _ } -> Some v
        | _ -> None)
      entries
  in
  assert_that ivar_values (equal_to [ "RAID01"; "RAID02" ]);
  let released_phases =
    List.filter_map
      (fun (e : Log.entry) ->
        match e.event with
        | Log.Barrier_release { phase; _ } -> Some phase
        | _ -> None)
      entries
  in
  assert_that released_phases
    (equal_to
       [
         "lobby_joined";
         "battle_started";
         "battle_ended";
         "round_done";
         "lobby_joined";
         "battle_started";
         "battle_ended";
         "round_done";
       ])

let test_four_console_run _ =
  let host_config = unwrap_ok (Cfg.make ~rounds:1 ~host_resets:true ()) in
  let _, host_steps =
    make_fake_host ~codes:[ "TERA4P" ] ~turns_per_round:1 ~outcome:Won
  in
  let j1_trace, j1_steps = make_fake_joiner ~turns_per_round:1 ~outcome:Won in
  let j2_trace, j2_steps = make_fake_joiner ~turns_per_round:2 ~outcome:Won in
  let j3_trace, j3_steps = make_fake_joiner ~turns_per_round:1 ~outcome:Won in
  let joiners : Farmer.joiner list =
    [
      {
        slot = "joiner_1";
        config = unwrap_ok (Cfg.make ~move_slot:1 ~ball:"poke" ());
        steps = j1_steps;
      };
      {
        slot = "joiner_2";
        config =
          unwrap_ok (Cfg.make ~move_slot:2 ~cheer_turn:1 ~ball:"ultra" ());
        steps = j2_steps;
      };
      {
        slot = "joiner_3";
        config = unwrap_ok (Cfg.make ~move_slot:4 ~catch:false ());
        steps = j3_steps;
      };
    ]
  in
  let summary =
    unwrap_ok
      (Farmer.run ~phase_timeout_s:5.0 ~host_config ~host_steps ~joiners ())
  in
  assert_that summary.rounds_completed (equal_to ~printer:string_of_int 1);
  assert_that j1_trace.received_codes (equal_to [ "TERA4P" ]);
  assert_that j2_trace.received_codes (equal_to [ "TERA4P" ]);
  assert_that j3_trace.received_codes (equal_to [ "TERA4P" ]);
  assert_that j2_trace.actions
    (equal_to ~printer:[%show: battle_action list] [ Cheer; Attack 2 ]);
  assert_that j3_trace.post_calls (equal_to [ (Won, false, "poke") ])

let test_joiner_lobby_failure_cancels_siblings _ =
  let log = Log.create_memory () in
  let host_config = unwrap_ok (Cfg.make ~rounds:1 ()) in
  let _, host_steps =
    make_fake_host ~codes:[ "FAIL01" ] ~turns_per_round:1 ~outcome:Won
  in
  let _, healthy_steps = make_fake_joiner ~turns_per_round:1 ~outcome:Won in
  let failing_steps =
    {
      healthy_steps with
      open_portal_and_join = (fun ~code:_ -> Error "link code rejected");
    }
  in
  let joiners : Farmer.joiner list =
    [
      { slot = "joiner_1"; config = Cfg.default; steps = failing_steps };
      { slot = "joiner_2"; config = Cfg.default; steps = healthy_steps };
    ]
  in
  let res =
    Farmer.run ~log ~phase_timeout_s:5.0 ~host_config ~host_steps ~joiners ()
  in
  assert_that res (is_error_and_holds (contains_substring "link code rejected"));
  let has_cancel =
    List.exists
      (fun (e : Log.entry) ->
        match e.event with Log.Scope_cancel _ -> true | _ -> false)
      (Log.entries log)
  in
  assert_that has_cancel (equal_to true)

let test_joiner_battle_failure_cancels_siblings _ =
  let host_config = unwrap_ok (Cfg.make ~rounds:1 ()) in
  let _, host_steps =
    make_fake_host ~codes:[ "BTL001" ] ~turns_per_round:10 ~outcome:Won
  in
  let _, healthy_steps = make_fake_joiner ~turns_per_round:10 ~outcome:Won in
  let failing_steps =
    {
      healthy_steps with
      read_battle_turn = (fun () -> Error "console disconnected");
    }
  in
  let joiners : Farmer.joiner list =
    [
      { slot = "joiner_1"; config = Cfg.default; steps = failing_steps };
      { slot = "joiner_2"; config = Cfg.default; steps = healthy_steps };
    ]
  in
  let res =
    Farmer.run ~phase_timeout_s:5.0 ~host_config ~host_steps ~joiners ()
  in
  assert_that res
    (is_error_and_holds (contains_substring "console disconnected"))

let test_rejects_invalid_joiner_counts _ =
  let host_config = unwrap_ok (Cfg.make ~rounds:1 ()) in
  let _, host_steps =
    make_fake_host ~codes:[ "CODE01" ] ~turns_per_round:1 ~outcome:Won
  in
  assert_that
    (Farmer.run ~host_config ~host_steps ~joiners:[] ())
    (is_error_and_holds (contains_substring "1 to 3 joiners"));
  let mk slot =
    let _, steps = make_fake_joiner ~turns_per_round:1 ~outcome:Won in
    ({ slot; config = Cfg.default; steps } : Farmer.joiner)
  in
  let four_joiners = List.map mk [ "j1"; "j2"; "j3"; "j4" ] in
  assert_that
    (Farmer.run ~host_config ~host_steps ~joiners:four_joiners ())
    (is_error_and_holds (contains_substring "1 to 3 joiners"))

let () =
  run_test_tt_main
    ("sv_tera_multi_farmer"
    >::: [
           "config defaults and role-based catch"
           >:: test_config_defaults_and_catch_role;
           "config parsing and validation" >:: test_config_parse_and_validate;
           "raid battle loop handles cheer and terastallize"
           >:: test_raid_battle_loop;
           "2-console multi-round run with host reset and coord log"
           >:: test_two_console_multi_round_and_coord_log;
           "4-console run shares link code across all 3 joiners"
           >:: test_four_console_run;
           "joiner lobby failure cancels host and siblings without deadlock"
           >:: test_joiner_lobby_failure_cancels_siblings;
           "joiner battle failure cancels host and siblings without deadlock"
           >:: test_joiner_battle_failure_cancels_siblings;
           "rejects invalid joiner counts"
           >:: test_rejects_invalid_joiner_counts;
         ])
