(* The ball of an RNG hunt, from the check before its first reset to a shiny's
   last throw: the bag must hold the ball the plan names; a shiny met when that
   ball is gone is thrown the next best one, never an unnamed Master Ball; and
   with no ball left it stays on the screen for a person. A miss's calibration
   catch takes a Master Ball by its row only when the reset gives it back. *)

open OUnit2
open Matchers
open Frlg_actions
module CR = Pokemon_catch.Catch_runner
module Pocket = Fake_ball_pocket

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let text = equal_to ~printer:Fun.id
let texts = equal_to ~printer:(String.concat ", ")

(* The check before the hunt. *)

let state =
  let config : Checkpoint_state.config =
    {
      world = Frlg_overworld_fixtures.Frlg_world.pallet;
      gait = Walking;
      flee = (fun () -> Ok ());
      flags = (fun _ -> false);
      party = None;
      grind_cap = None;
      center = None;
      reload = (fun () -> Ok ());
      program_options = Run_options.none;
      default_frame_model = Wild_rng_plan.default_frame_model;
      rng_reset_mode = Rng_reset.Mgba;
      console_id = None;
      open_stage = Fun.const (Error "no living dex");
      log = ignore;
    }
  in
  Checkpoint_state.create config ~start:None

let event : Pokemon_engine.Plan.event =
  {
    id = "catch";
    kind = Named_action [];
    way = None;
    why = "";
    skip_if = [];
    declared_after = None;
    once_per_save = false;
    time_limit_s = None;
  }

(* The action on a bag without the plan's ball: outside a run, so a button
   pressed or a frame read would end the test. *)
let refused action json =
  let ball_held _ = Ok false in
  match action ?ball_held:(Some ball_held) state event (obj json) with
  | Ok () -> "ran"
  | Error cause -> Pokemon_engine.Failure.cause_to_string cause

let no_luxury_ball = "no_ball: no luxury-ball in the Poké Balls pocket"

let wild_refused _ =
  assert_that
    (refused Checkpoint_rng_actions.wild_rng
       {|{"species": "ekans", "location": "route_10", "tid": 12345,
          "sid": 54321, "ball": "luxury-ball"}|})
    (text no_luxury_ball)

let static_refused _ =
  assert_that
    (refused Checkpoint_rng_actions.static_rng
       {|{"species": "zapdos", "tid": 1, "sid": 2, "ball": "luxury-ball"}|})
    (text no_luxury_ball)

(* The ball asked for when the args name [ball], or none. *)
let refused_ball action args =
  refused action (Printf.sprintf {|{%s, "tid": 1, "sid": 2}|} args)

let ekans = {|"species": "ekans", "location": "route_10"|}
let zapdos = {|"species": "zapdos"|}

let unnamed_ball action args _ =
  assert_that (refused_ball action args) (text no_luxury_ball)

let named_ball_kept _ =
  assert_that
    (refused_ball Checkpoint_rng_actions.wild_rng
       (ekans ^ {|, "ball": "great-ball"|}))
    (text "no_ball: no great-ball in the Poké Balls pocket")

let plain_capture_ball _ =
  let plan = Capture_plan.decode (obj {|{"species": "ekans"}|}) in
  assert_that (Result.get_ok plan).ball (text "poke-ball")

let fallback : Wild_rng_plan.trainer_ids = { tid = Some 1; sid = Some 2 }
let ball = equal_to ~printer:(Option.value ~default:"none")

let static_ball json =
  Static_rng.named_ball (Result.get_ok (Static_rng.decode ~fallback (obj json)))

let parked_needs_none _ =
  assert_that
    (static_ball {|{"species": "raikou", "park_on_shiny": true}|})
    (ball None)

let row_needs_none _ =
  assert_that
    (static_ball
       {|{"species": "raikou", "shiny_ball_row": "cal", "cal_ball_row": 1}|})
    (ball None)

(* The throws of a hunt. *)

let capture =
  Result.get_ok
    (Capture_plan.read ~where:""
       (obj {|{"species": "ekans", "ball": "luxury-ball", "balls": 10}|}))

let target : Rng_calibrated_steps.rng_target =
  {
    seed = 0;
    table_delay_ms = 0;
    advance = 0;
    timings =
      {
        seed_delay_ms = 0;
        csf_delay_ms = 0;
        recap_delay_ms = 0;
        teachy_delay_ms = 0;
        ingame_delay_ms = 0;
      };
    description = "a target";
    adapt_policy = Fun.id;
  }

let spec : Rng_calibrated_steps.spec =
  {
    prefix = "Wild RNG";
    is_switch = true;
    total_attempts = 2;
    cal_ball_row = None;
    capture;
    catch_mode = Throw_only;
    visual_shiny_check = true;
    keeps_shiny = Fun.const true;
    keep_plain = false;
    initial_boot_offset_ms = 0;
    initial_ingame_offset = 0;
    calibration_catch =
      (fun ~species:_ -> Some (Wild_rng_plan.throw_only_policy capture));
    initial_target = target;
    find_target =
      (fun ~boot_offset_ms:_
        ~ingame_offset:_
        ~csf_offset:_
        ~exclude_targets:_
      -> Ok target);
    find_encounter = (fun _ () -> true);
    reset_mode = Mgba;
    calibrate_miss =
      (fun ~label:_
        ~slot:_
        ~target:_
        ~calibrator
        ~used_boot_offset_ms:_
        ~used_ingame_offset:_
        ~used_csf_offset:_
        _
      -> (calibrator, None));
  }

let summary : CR.summary =
  { turns = 0; balls_thrown = 0; switches = 0; heals = 0 }

(* A battle whose foe breaks out of every ball, [throws] times. *)
let break_out ~throws pocket ~log (config : Battle_catch_steps.config)
    (policy : Rng_calibrated_steps.policy) : CR.outcome =
  let rec go left =
    if left = 0 then CR.Paused { reason = "max balls reached"; summary }
    else
      match
        Battle_ball.throw_with (Pocket.game_steps pocket) ~log config.ball
          policy.ball_name
      with
      | Thrown _ -> go (left - 1)
      | No_ball _ | Not_thrown _ -> CR.No_balls summary
  in
  go throws

let policy_catch ?(spec = spec) ~throws pocket =
  let steps =
    Rng_calibrated_steps.make ~log:ignore ~show_counters:ignore
      ~run_catch:(break_out ~throws pocket)
      ~read_foe:(fun () -> None)
      spec
  in
  (steps, Option.get steps.policy_catch)

let shiny_thrown ~throws rows =
  let pocket = Pocket.make rows in
  let _, catch = policy_catch ~throws pocket in
  ignore (catch.catch_battle ~shiny:true : CR.outcome);
  Pocket.thrown pocket

let next_best_when_gone _ =
  assert_that
    (shiny_thrown ~throws:4
       [ "GREAT BALL"; "POKé BALL"; "MASTER BALL"; "LUXURY BALL"; "ULTRA BALL" ])
    (texts [ "LUXURY BALL"; "ULTRA BALL"; "GREAT BALL"; "POKé BALL" ])

let master_ball_kept _ =
  assert_that (shiny_thrown ~throws:1 [ "MASTER BALL" ]) (texts [])

(* A hunt of 2 attempts that meets a shiny each time, with these balls. *)
let hunt rows =
  let resets = ref 0 and handed_over = ref 0 in
  let find_encounter _ () =
    incr resets;
    true
  in
  let steps, catch =
    policy_catch
      ~spec:{ spec with find_encounter }
      ~throws:10 (Pocket.make rows)
  in
  let reading : Frlg_readers.Shiny_encounter_reader.reading =
    { verdict = Shiny; wild_intro_ms = None; phase = Intro_complete }
  in
  let catch =
    {
      catch with
      detect_shiny = Some (Fun.const reading);
      hand_over = (fun _ -> incr handed_over);
    }
  in
  let r =
    Wild_rng.run
      { steps with policy_catch = Some catch }
      { capture with max_encounters = 2 }
      ~party:0
  in
  Printf.sprintf "%s after %d resets, handed over %d times"
    (Option.value ~default:"passes" (Wild_rng.failure_code r.end_))
    !resets !handed_over

let left_for_a_person _ =
  assert_that
    (hunt [ "LUXURY BALL"; "MASTER BALL" ])
    (text
       (Pokemon_engine.needs_takeover_code
      ^ " after 1 resets, handed over 1 times"))

(* The limits a catch runs with, in a hunt whose plan stops at 5 balls. *)
let limits ~shiny =
  let seen = ref (0, 0) in
  let steps =
    Rng_calibrated_steps.make ~log:ignore ~show_counters:ignore
      ~run_catch:(fun ~log:_ _ policy ->
        seen := (policy.max_balls, policy.max_turns);
        CR.No_balls summary)
      ~read_foe:(fun () -> None)
      { spec with capture = { capture with max_balls = 5 } }
  in
  let catch = Option.get steps.policy_catch in
  ignore (catch.catch_battle ~shiny : CR.outcome);
  !seen

let balls_and_turns =
  equal_to ~printer:(fun (balls, turns) ->
      Printf.sprintf "%d balls, %d turns" balls turns)

let shiny_past_the_limits _ =
  assert_that (limits ~shiny:true) (balls_and_turns (999, 2997))

let others_keep_the_limits _ =
  assert_that (limits ~shiny:false) (balls_and_turns (5, 80))

(* A miss caught with the ball on row 1, a Master Ball the plan does not name. *)
let miss_thrown ~keep_plain =
  let pocket = Pocket.make [ "LUXURY BALL"; "MASTER BALL" ] in
  let spec = { spec with keep_plain; cal_ball_row = Some 1 } in
  let _, catch = policy_catch ~spec ~throws:1 pocket in
  ignore (catch.on_miss ~party:0 : Wild_rng.miss_catch option);
  Pocket.thrown pocket

let miss_takes_master _ =
  assert_that (miss_thrown ~keep_plain:false) (texts [ "MASTER BALL" ])

let kept_miss_takes_no_master _ =
  assert_that (miss_thrown ~keep_plain:true) (texts [])

let () =
  run_test_tt_main
    ("hunt_ball"
    >::: [
           "wild_rng without its ball in the bag does not start"
           >:: wild_refused;
           "static_rng without its ball in the bag does not start"
           >:: static_refused;
           "wild_rng with no ball named takes a Luxury Ball"
           >:: unnamed_ball Checkpoint_rng_actions.wild_rng ekans;
           "static_rng with no ball named takes a Luxury Ball"
           >:: unnamed_ball Checkpoint_rng_actions.static_rng zapdos;
           "a hunt's named ball is kept" >:: named_ball_kept;
           "a plain capture with no ball named takes a Poké Ball"
           >:: plain_capture_ball;
           "a shiny to be parked needs no ball" >:: parked_needs_none;
           "a shiny caught from a row needs no ball by name" >:: row_needs_none;
           "a shiny when the plan's ball is gone: the next best"
           >:: next_best_when_gone;
           "a shiny with only an unnamed Master Ball: it is not thrown"
           >:: master_ball_kept;
           "a shiny is thrown balls past the plan's limits"
           >:: shiny_past_the_limits;
           "another foe's catch keeps the plan's limits"
           >:: others_keep_the_limits;
           "a shiny with no ball left is not reset away" >:: left_for_a_person;
           "a miss takes the row's Master Ball, the reset gives it back"
           >:: miss_takes_master;
           "keep_plain: a miss may be kept, so takes no Master Ball"
           >:: kept_miss_takes_no_master;
         ])
