(* Sv_actions.Wild_battle: verifies species checking via Y Check Status card
   (matching target, non-target, error propagation), Poké Ball throwing with
   breakout retries and ball budget exhaustion, and fleeing with blocked-escape
   retries.

   Fakes: [fake_game_steps] stubs [Wild_battle.game_steps] with scripted
   outcomes and synthetic [Battle_status_card] probe measurements. *)

open OUnit2
open Matchers
open Sv_actions
open Sv_readers

let targets : Battle_status_card.target list =
  [
    { name = "fletchling"; template = "sv.species.fletchling" };
    { name = "ralts"; template = "sv.species.ralts" };
  ]

let stats (r, g, b) (sr, sg, sb) : Wire.probe_result =
  Wire.Color_stats { mean = { r; g; b }; stddev = { r = sr; g = sg; b = sb } }

let status_m scores : Effects.measurements =
  {
    seq = 1;
    t_ms = 0.;
    probes =
      [
        ( "sv.battle_status_card.top",
          stats (35.9, 52.1, 66.1) (19.0, 12.9, 11.0) );
        ( "sv.battle_status_card.bottom",
          stats (255.0, 228.6, 2.8) (0.0, 2.7, 16.5) );
      ]
      @ List.map
          (fun (name, score) ->
            ( "sv.battle_status_card.species." ^ name,
              Wire.Template_ncc { score; x = 0.46; y = 0.23 } ))
          scores;
  }

let fake_game_steps ?(open_card = fun () -> Ok (status_m []))
    ?(close_card = fun () -> Ok ()) ?(throws = [ Wild_battle.Caught ])
    ?(flees = [ Wild_battle.Fled ]) () : Wild_battle.game_steps =
  let throw_q = ref throws in
  let flee_q = ref flees in
  {
    open_status_card = open_card;
    close_status_card = close_card;
    throw_poke_ball =
      (fun () ->
        match !throw_q with
        | x :: xs ->
            throw_q := xs;
            x
        | [] -> Wild_battle.Throw_timeout);
    attempt_flee =
      (fun () ->
        match !flee_q with
        | x :: xs ->
            flee_q := xs;
            x
        | [] -> Wild_battle.Flee_timeout);
    log = (fun _ -> ());
  }

let test_check_species_match_and_miss _ =
  let hit =
    fake_game_steps
      ~open_card:(fun () ->
        Ok (status_m [ ("fletchling", 0.91); ("ralts", 0.35) ]))
      ()
  in
  assert_that
    (Wild_battle.check_species hit targets)
    (equal_to (Ok (Some ("fletchling", 0.91))));
  let miss =
    fake_game_steps
      ~open_card:(fun () ->
        Ok (status_m [ ("fletchling", 0.42); ("ralts", 0.39) ]))
      ()
  in
  assert_that (Wild_battle.check_species miss targets) (equal_to (Ok None))

let test_catch_retries_and_budget _ =
  let steps =
    fake_game_steps
      ~throws:
        [ Wild_battle.Broke_out; Wild_battle.Broke_out; Wild_battle.Caught ]
      ()
  in
  assert_that
    (Wild_battle.catch_with_poke_ball ~max_balls:5 steps)
    (equal_to (Ok 3));
  let exhausted =
    fake_game_steps ~throws:[ Wild_battle.Broke_out; Wild_battle.Broke_out ] ()
  in
  assert_that (Wild_battle.catch_with_poke_ball ~max_balls:2 exhausted) is_error

let test_flee_retries _ =
  let steps =
    fake_game_steps ~flees:[ Wild_battle.Blocked; Wild_battle.Fled ] ()
  in
  assert_that (Wild_battle.flee_wild ~max_attempts:3 steps) (equal_to (Ok ()));
  let stuck =
    fake_game_steps ~flees:[ Wild_battle.Blocked; Wild_battle.Blocked ] ()
  in
  assert_that (Wild_battle.flee_wild ~max_attempts:2 stuck) is_error

let () =
  run_test_tt_main
    ("Sv_actions.Wild_battle"
    >::: [
           "check_species matches and misses"
           >:: test_check_species_match_and_miss;
           "catch retries on breakout and enforces budget"
           >:: test_catch_retries_and_budget;
           "flee retries on blocked escape" >:: test_flee_retries;
         ])
