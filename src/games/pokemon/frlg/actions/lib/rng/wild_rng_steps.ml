module M = Menu_input
module T = Frlg_rng.Rng_timings
module P = Wild_rng_plan
module WT = Frlg_rng.Wild_target
module Cal = Rng_calibrated_steps

(* The fork's press lengths (ms). *)
let seed_hold_ms = 3000
let tap_ms = 50
let recap_release_ms = 2450
let menu_hold_ms = 200
let menu_release_ms = 300
let party_open_ms = 1000
let sweet_scent_release_ms = 800
let battle_timeout_ms = 20000

(* After the hook A: the battle's transition, then a look for the box. *)
let reel_battle_ms = 5000
let reel_box_ms = 500

(* Casts before giving up: 24 coin-flip no nibbles in a row never happen; a hook
   text not ready three times is a timing fault. *)
let reel_max_tries = 24
let reel_max_not_ready = 3

(* A no nibble recasts a frame later: the bite roll moves, the hook A not. *)
let cast_step_ms = 17
let hold = M.hold

(* set_seed_after_delay and load_game_after_delay. *)
let title_presses (t : T.t) =
  [
    Wire.Wait { wait_ms = t.seed_delay_ms };
    hold ~hold_ms:seed_hold_ms ~cooldown_ms:0 Wire.A;
    Wire.Wait { wait_ms = t.csf_delay_ms - seed_hold_ms };
    hold ~hold_ms:tap_ms ~cooldown_ms:t.recap_delay_ms Wire.A;
    hold ~hold_ms:tap_ms ~cooldown_ms:recap_release_ms Wire.B;
  ]

(* use_sweet_scent: the last party slot's menu, Sweet Scent after the wait. *)
let sweet_scent_presses (t : T.t) =
  let menu = hold ~hold_ms:menu_hold_ms ~cooldown_ms:menu_release_ms in
  [
    menu Wire.Start;
    menu Wire.Down;
    hold ~hold_ms:menu_hold_ms ~cooldown_ms:party_open_ms Wire.A;
    menu Wire.Up;
    menu Wire.Up;
    menu Wire.A;
    hold ~hold_ms:menu_hold_ms
      ~cooldown_ms:(t.ingame_delay_ms - T.sweet_scent_fixed_duration_ms)
      Wire.Down;
    hold ~hold_ms:menu_hold_ms ~cooldown_ms:sweet_scent_release_ms Wire.A;
  ]

let blind_presses t = title_presses t @ sweet_scent_presses t

(* The registered Super Rod cast on Select a fixed lead before the end of the
   in-game wait, and the one A on "on the hook!" at its end. *)
let super_rod_presses ?(cast_shift_ms = 0) (t : T.t) =
  let lead = T.super_rod_fixed_duration_ms - cast_shift_ms in
  title_presses t
  @ [
      Wire.Wait { wait_ms = max 0 (t.ingame_delay_ms - lead) };
      hold ~hold_ms:menu_hold_ms ~cooldown_ms:(lead - menu_hold_ms) Wire.Select;
      hold ~hold_ms:tap_ms ~cooldown_ms:0 Wire.A;
    ]

let blind_presses_for (m : Wild_rng_plan.encounter_method) t =
  match m with
  | Grass | Surf -> blind_presses t
  | Super_rod -> super_rod_presses t

type reel = Battle | No_nibble | Hook_not_ready

let reel_outcome () =
  match
    Effects.await ~timeout_ms:reel_battle_ms
      Frlg_readers.Battle_screen.battle_shows
  with
  | Holds _ -> Battle
  | Timeout -> (
      let box () =
        Effects.await ~timeout_ms:reel_box_ms Frlg_readers.Dialog.dialog_up
      in
      match Effects.with_probes Frlg_readers.Dialog.probes box with
      | Holds _ -> Hook_not_ready
      | Timeout -> No_nibble)

let log_hook_timing ~log (r : Rng_reset.timed) =
  log
    (Printf.sprintf
       "Wild RNG (super_rod): hook A planned %d ms after the batch start, \
        realised %.0f ms (batch end)."
       r.planned_ms
       (r.done_ms -. r.started_ms))

(* One cast from its own reset, and what its single timed A gave. *)
let cast ~log reset_mode t ~cast_shift_ms n =
  if n > 1 then
    log
      (Printf.sprintf
         "Wild RNG (super_rod): resetting for blind presses, the cast %d ms \
          later."
         cast_shift_ms);
  let timed =
    Rng_reset.reset_and_time ~log reset_mode
      (super_rod_presses ~cast_shift_ms t)
  in
  log_hook_timing ~log timed;
  reel_outcome ()

let retry_reason = function
  | Battle -> None
  | No_nibble -> Some "no nibble (the box closed with no battle)"
  | Hook_not_ready ->
      Some "the hook text was not ready by the target A (the box is up)"

let log_retry ~log n reason =
  log
    (Printf.sprintf
       "Wild RNG (super_rod): cast %d/%d: %s; retry from a reset, no \
        calibration sample."
       n reel_max_tries reason)

let log_no_battle ~log reason =
  log ("Wild RNG (super_rod): no wild battle: " ^ reason ^ ".")

let next_shift ~cast_shift_ms = function
  | No_nibble -> cast_shift_ms + cast_step_ms
  | Battle | Hook_not_ready -> cast_shift_ms

let not_ready_after ~not_ready = function
  | Hook_not_ready -> not_ready + 1
  | Battle | No_nibble -> not_ready

let given_up ~not_ready n =
  if n > reel_max_tries then
    Some (Printf.sprintf "%d casts without one" reel_max_tries)
  else if not_ready >= reel_max_not_ready then
    Some
      (Printf.sprintf "the hook text not ready by the A %d times"
         reel_max_not_ready)
  else None

(* Casts until a battle; a cast with no Pokemon to read is no sample. *)
let rec reel_tries ~log reset_mode t ~cast_shift_ms ~not_ready n =
  match given_up ~not_ready n with
  | Some reason ->
      log_no_battle ~log reason;
      false
  | None ->
      cast ~log reset_mode t ~cast_shift_ms n
      |> after_cast ~log reset_mode t ~cast_shift_ms ~not_ready n

and after_cast ~log reset_mode t ~cast_shift_ms ~not_ready n outcome =
  match retry_reason outcome with
  | None -> true
  | Some reason ->
      log_retry ~log n reason;
      reel_tries ~log reset_mode t
        ~cast_shift_ms:(next_shift ~cast_shift_ms outcome)
        ~not_ready:(not_ready_after ~not_ready outcome)
        (n + 1)

let find_encounter ~log ?(reset_mode = Rng_reset.Mgba)
    ?(encounter_method = P.Grass) t () =
  log
    (Printf.sprintf "Wild RNG (%s): resetting for blind presses."
       (P.encounter_method_to_string encounter_method));
  match encounter_method with
  | P.Super_rod -> reel_tries ~log reset_mode t ~cast_shift_ms:0 ~not_ready:0 1
  | Grass | Surf -> (
      Rng_reset.reset_and_submit ~log reset_mode
        (blind_presses_for encounter_method t);
      match
        Effects.await ~timeout_ms:battle_timeout_ms
          Frlg_readers.Battle_screen.battle_shows
      with
      | Holds _ -> true
      | Timeout -> false)

let game_steps ~log ?show_counters ?reset_mode ?encounter_method t plan =
  Cal.capture_steps ~log ?show_counters
    ~find_encounter:(find_encounter ~log ?reset_mode ?encounter_method t)
    plan

let legacy_catch = Cal.legacy_catch
let policy_catch_for = Cal.policy_catch_for

let policy_catch_steps ~log ?reset_mode ?encounter_method ~timings
    ?(visual_shiny_check = false) ?(on_miss = fun ~party:_ -> ()) ~config
    ~policy () =
  Cal.make_policy_catch ~log
    ~find_encounter:(find_encounter ~log ?reset_mode ?encounter_method timings)
    ~visual_shiny_check ~on_miss ~config ~policy

let check_summary = Cal.check_summary
let shiny_at ~log ~slot = check_summary ~log ~slot ~read_miss:false = `Shiny

let rng_target_of_wild (tgt : WT.t) : Cal.rng_target =
  {
    seed = tgt.seed;
    table_delay_ms = tgt.table_delay_ms;
    advance = tgt.advance;
    timings = tgt.timings;
    description = WT.describe tgt;
  }

let report_wild_miss ~log ~label (plan : P.t) ~target ~is_switch ?persistence
    ~encounter ~species correction observation =
  let timing : Rng_miss_calibration.target =
    {
      seeds = plan.seeds;
      seed_shift = plan.seed_shift;
      seed = target.Cal.seed;
      delay_ms = target.table_delay_ms;
      advance = target.advance;
    }
  in
  let persistence = if is_switch then persistence else None in
  Rng_miss_calibration.report_and_calibrate ~log ~label ~species ~encounter
    ~target:timing ?persistence correction observation

let calibrate_wild_miss ~log (plan : P.t) ~is_switch ?persistence ~label
    ~(target : Cal.rng_target) ~calibrator ~used_boot_offset_ms
    ~used_ingame_offset (miss : Rng_miss_calibration.summary_miss) =
  let species = Option.value ~default:plan.species miss.species in
  match P.slots plan with
  | Error e ->
      log (label ^ " miss search skipped: " ^ e);
      None
  | Ok slots ->
      let encounter : Rng_miss_calibration.encounter =
        Wild { slots; super_rod = plan.encounter_method = P.Super_rod }
      in
      let correction : _ Rng_miss_calibration.correction =
        Rolling { calibrator; used_boot_offset_ms; used_ingame_offset }
      in
      report_wild_miss ~log ~label plan ~target ~is_switch ?persistence
        ~encounter ~species correction miss.observation

(* A wild miss is caught Spore first, so the hook neither shrugs off balls nor
   catches Effect Spore's poison (testing-3: an awake one broke 5 balls). The
   Spore user never heals (floor 0): the bag's first item is no potion, and a
   heal ended the catch (testing-4). A foe with catch rate under 100 (Gyarados,
   45) is left uncaught: asleep at full HP it broke 6 balls (testing-4). *)
let calibration_max_balls = 10
let calibration_min_catch_rate = 100

let hard_to_catch species =
  match Catch_ball_budget.catch_rate species with
  | Some rate -> rate < calibration_min_catch_rate
  | None -> false

let calibration_policy ~ball =
  let p =
    Battle_catch_steps.spore_ball_policy ~ball_name:ball
      ~max_balls:calibration_max_balls ()
  in
  let never_heal (r : Pokemon_catch.Catch_state.role_config) =
    { r with hp_floor = 0.0 }
  in
  { p with status_setter = Option.map never_heal p.status_setter }

let wild_calibration_catch ~log ~ball ~species =
  match species () with
  | Some s when hard_to_catch s ->
      log
        (Printf.sprintf "Wild RNG: a %s (catch rate under %d) is not caught." s
           calibration_min_catch_rate);
      None
  | Some _ | None -> Some (calibration_policy ~ball)

let live_calibrated_game_steps ~log ?(reset_mode = Rng_reset.Mgba) ?persistence
    (plan : P.t) (tgt : WT.t) : Wild_rng.game_steps =
  let is_switch = plan.frame_model = "switch" in
  let find_target ~boot_offset_ms ~ingame_offset ~exclude_targets =
    let p = { plan with boot_offset_ms; ingame_offset } in
    Result.map rng_target_of_wild (P.target ~exclude_targets p)
  in
  Cal.make ~log
    {
      prefix = "Wild RNG";
      is_switch;
      total_attempts = plan.capture.max_encounters;
      cal_ball_row = plan.cal_ball_row;
      capture = plan.capture;
      calibration_catch = wild_calibration_catch ~log ~ball:plan.capture.ball;
      catch_mode = plan.catch_mode;
      visual_shiny_check = plan.visual_shiny_check;
      initial_boot_offset_ms = plan.boot_offset_ms;
      initial_ingame_offset = plan.ingame_offset;
      initial_target = rng_target_of_wild tgt;
      find_target;
      find_encounter =
        find_encounter ~log ~reset_mode ~encounter_method:plan.encounter_method;
      calibrate_miss = calibrate_wild_miss ~log plan ~is_switch ?persistence;
    }
