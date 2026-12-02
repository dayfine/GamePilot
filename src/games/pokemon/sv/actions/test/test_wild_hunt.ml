(* Sv_actions.Wild_hunt: verifies the overworld hunt state machine — skipping
   already-caught lock-ons, engaging uncaught wild Pokémon, fleeing non-targets,
   catching each target species until the target list is satisfied, and failing
   when patrol or encounter limits are exceeded.

   Fakes: [fake_game_steps] drives [Wild_hunt.game_steps] from scripted queues
   of lock states, patrol bumps, and battle species scores. *)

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

let pop q default =
  match !q with
  | x :: xs ->
      q := xs;
      x
  | [] -> default

let fake_game_steps ~locks ~encounters ~patrols () =
  let lock_q = ref locks in
  let enc_q = ref encounters in
  let patrol_q = ref patrols in
  let turns = ref 0 in
  let flees = ref 0 in
  let battle : Wild_battle.game_steps =
    {
      open_status_card = (fun () -> Ok (status_m (pop enc_q [])));
      close_status_card = (fun () -> Ok ());
      throw_poke_ball = (fun () -> Wild_battle.Caught);
      attempt_flee =
        (fun () ->
          incr flees;
          Wild_battle.Fled);
      log = (fun _ -> ());
    }
  in
  let steps : Wild_hunt.game_steps =
    {
      check_lock = (fun () -> pop lock_q Wild_hunt.No_lock);
      engage_locked = (fun () -> Wild_hunt.Battle_started);
      patrol_step = (fun _ -> pop patrol_q false);
      turn_past_caught = (fun () -> incr turns);
      battle;
      log = (fun _ -> ());
    }
  in
  (steps, turns, flees)

let test_hunts_two_targets_skipping_caught_and_fleeing_miss _ =
  let steps, turns, flees =
    fake_game_steps
      ~locks:
        [
          Wild_hunt.Locked_caught;
          Wild_hunt.Locked_uncaught;
          Wild_hunt.Locked_uncaught;
          Wild_hunt.No_lock;
        ]
      ~encounters:
        [
          [ ("fletchling", 0.30); ("ralts", 0.35) ];
          [ ("fletchling", 0.90); ("ralts", 0.32) ];
          [ ("ralts", 0.89) ];
        ]
      ~patrols:[ false; true ] ()
  in
  assert_that
    (Wild_hunt.hunt steps targets)
    (equal_to (Ok [ "fletchling"; "ralts" ]));
  assert_that !turns (equal_to 1);
  assert_that !flees (equal_to 1)

let test_respects_patrol_limit _ =
  let steps, _, _ =
    fake_game_steps ~locks:[] ~encounters:[] ~patrols:[ false; false; false ] ()
  in
  assert_that (Wild_hunt.hunt ~max_patrol_steps:2 steps targets) is_error

let () =
  run_test_tt_main
    ("Sv_actions.Wild_hunt"
    >::: [
           "skips caught, flees non-target, catches both targets"
           >:: test_hunts_two_targets_skipping_caught_and_fleeing_miss;
           "stops at max_patrol_steps" >:: test_respects_patrol_limit;
         ])
