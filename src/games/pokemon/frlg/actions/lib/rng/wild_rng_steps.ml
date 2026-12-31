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

(* The fork's fishing wait: 50 ms times 0 to 20 before the cast. The fork
   draws it at random; GamePilot has no RNG boundary, so it cycles the 21 waits,
   one per reset, deterministic and replayable. *)
let fishing_rng_wait_step_ms = 50
let fishing_rng_waits = 21
let fishing_hook_release_ms = 800
let fishing_max_resets = fishing_rng_waits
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

(* use_sweet_scent: the last party slot's menu, Sweet Scent after the wait.
   In the Safari Zone (safari_route_ms, the presses before it) the Start menu
   has RETIRE on top, one Down more, and the gate's dialog and the walk come
   out of the wait. *)
let sweet_scent_presses ?safari_route_ms (t : T.t) =
  let menu = hold ~hold_ms:menu_hold_ms ~cooldown_ms:menu_release_ms in
  let retire_row, wait_ms =
    match safari_route_ms with
    | None -> ([], t.ingame_delay_ms - T.sweet_scent_fixed_duration_ms)
    | Some route_ms ->
        ( [ menu Wire.Down ],
          t.ingame_delay_ms - route_ms - T.safari_sweet_scent_fixed_duration_ms
        )
  in
  [ menu Wire.Start; menu Wire.Down ]
  @ retire_row
  @ [
      hold ~hold_ms:menu_hold_ms ~cooldown_ms:party_open_ms Wire.A;
      menu Wire.Up;
      menu Wire.Up;
      menu Wire.A;
      hold ~hold_ms:menu_hold_ms ~cooldown_ms:wait_ms Wire.Down;
      hold ~hold_ms:menu_hold_ms ~cooldown_ms:sweet_scent_release_ms Wire.A;
    ]

let blind_presses t = title_presses t @ sweet_scent_presses t

(* The fork's Safari Zone targets: the gate's dialog and the walk, then
   Sweet Scent from the Safari Start menu. *)
let safari_presses route t =
  let safari_route_ms = Safari_zone_presses.duration_ms route in
  title_presses t
  @ Safari_zone_presses.presses route
  @ sweet_scent_presses ~safari_route_ms t

(* The fork's registered rod use: the wait, the rod cast (Minus on the
   fork's controller, Select here), and A on "on the hook!" at the end of the
   in-game wait. *)
let super_rod_presses ?(rng_wait_ms = 0) (t : T.t) =
  let wait =
    if rng_wait_ms > 0 then [ Wire.Wait { wait_ms = rng_wait_ms } ] else []
  in
  title_presses t @ wait
  @ [
      hold ~hold_ms:menu_hold_ms
        ~cooldown_ms:
          (t.ingame_delay_ms - rng_wait_ms - T.super_rod_fixed_duration_ms)
        Wire.Select;
      hold ~hold_ms:menu_hold_ms ~cooldown_ms:fishing_hook_release_ms Wire.A;
    ]

let fishing_rng_wait_ms ~reset =
  fishing_rng_wait_step_ms * (reset mod fishing_rng_waits)

let blind_presses_for (m : Wild_rng_plan.encounter_method) t =
  match m with
  | Grass | Surf -> blind_presses t
  | Safari route -> safari_presses route t
  | Good_rod | Super_rod -> super_rod_presses t

let battle_shows () =
  match
    Effects.await ~timeout_ms:battle_timeout_ms
      Frlg_readers.Battle_screen.battle_shows
  with
  | Holds _ -> true
  | Timeout -> false

(* The fork's fishing loop: no battle (no nibble) resets with the next wait.
   Unlike the fork, whose resets count against its attempt limit, the resets
   stay inside one attempt, one per wait; none gives a calibration sample. *)
let rec fish ~log ~method_name reset_mode t ~resets n =
  let rng_wait_ms = fishing_rng_wait_ms ~reset:!resets in
  incr resets;
  log
    (Printf.sprintf "Wild RNG (%s): cast %d ms after the load." method_name
       rng_wait_ms);
  Rng_reset.reset_and_submit ~log reset_mode (super_rod_presses ~rng_wait_ms t);
  if battle_shows () then true
  else if n < fishing_max_resets then (
    log
      (Printf.sprintf "Wild RNG (%s): No battle triggered. Resetting..."
         method_name);
    fish ~log ~method_name reset_mode t ~resets (n + 1))
  else (
    log
      (Printf.sprintf "Wild RNG (%s): no battle in %d resets." method_name
         fishing_max_resets);
    false)

let find_encounter ~log ?(reset_mode = Rng_reset.Mgba)
    ?(encounter_method = P.Grass) ?(fishing_resets = ref 0) t () =
  let method_name = P.encounter_method_to_string encounter_method in
  log (Printf.sprintf "Wild RNG (%s): resetting for blind presses." method_name);
  match encounter_method with
  | P.Good_rod | P.Super_rod ->
      fish ~log ~method_name reset_mode t ~resets:fishing_resets 1
  | Grass | Surf | Safari _ ->
      Rng_reset.reset_and_submit ~log reset_mode
        (blind_presses_for encounter_method t);
      battle_shows ()

let game_steps ~log ?show_counters ?reset_mode ?encounter_method t plan =
  Cal.capture_steps ~log ?show_counters
    ~find_encounter:(find_encounter ~log ?reset_mode ?encounter_method t)
    plan

let legacy_catch = Cal.legacy_catch

let policy_catch_for ~log ?reset_mode ~find_encounter ?on_miss ~catch_mode
    ~visual_shiny_check capture =
  Cal.policy_catch_for ~log ?reset_mode ~find_encounter ?on_miss ~catch_mode
    ~visual_shiny_check capture

let policy_catch_steps ~log ~species ?reset_mode ?encounter_method ~timings
    ?(visual_shiny_check = false) ?(on_miss = fun ~party:_ -> None) ~config
    ~policy () =
  Cal.make_policy_catch ~log
    ~reset_mode:(Option.value reset_mode ~default:Rng_reset.Mgba)
    ~species
    ~find_encounter:(find_encounter ~log ?reset_mode ?encounter_method timings)
    ~visual_shiny_check ~on_miss ~config
    ~adapt:(fun () -> Fun.id)
    ~policy ()

let check_summary = Cal.check_summary

let shiny_at ~log ~species slot =
  match
    Summary_shiny_check.check_caught ~named:Fun.id ~log ~species ~slot
      ~read_miss:false
  with
  | `Shiny caught -> Some caught
  | `Not_shiny _ -> None

let star_at ~log ~species slot : Wild_rng.summary_reading =
  match shiny_at ~log ~species slot with
  | Some caught -> Star caught
  | None -> No_star None

let rng_target_of_wild (tgt : WT.t) : Cal.rng_target =
  {
    seed = tgt.seed;
    table_delay_ms = tgt.table_delay_ms;
    advance = tgt.advance;
    timings = tgt.timings;
    description = WT.describe tgt;
    adapt_policy = Fun.id;
  }

(* A miss of the target's species may be kept to breed from: its origin. *)
let report_origins ~log ~label (plan : P.t)
    (miss : Rng_miss_calibration.summary_miss) =
  let species = Capture_plan.target_name plan.capture.target in
  if miss.species = Some species then
    Some (Catch_origins.report ~log ~label ~species)
  else None

(* The fork's WildRng: refine_calibration_with_rare_candy with MAX_RARE_CANDIES
   on the caught Pokémon. *)
let calibrate_wild_miss ~log (plan : P.t) ~is_switch ?persistence
    ?(max_rare_candies = 0) ~label ~slot ~(target : Cal.rng_target) ~calibrator
    ~used_boot_offset_ms ~used_ingame_offset ~used_csf_offset
    (miss : Rng_miss_calibration.summary_miss) =
  let hunted = Capture_plan.target_name plan.capture.target in
  let species = Option.value ~default:hunted miss.species in
  match P.slots plan with
  | Error e ->
      log (label ^ " miss search skipped: " ^ e);
      (calibrator, None)
  | Ok slots ->
      let encounter : Rng_miss_calibration.encounter =
        Wild { slots; super_rod = plan.encounter_method = P.Super_rod }
      in
      let persistence = if is_switch then persistence else None in
      Rng_candy_refinement.calibrate ~log ~label ~species ~encounter
        ~target:
          (Cal.miss_target ~seeds:plan.seeds ~seed_shift:plan.seed_shift target)
        ?persistence
        ?candies:
          (Rng_candy_refinement.live ~log ~species ~max_rare_candies ~slot)
        (Rng_miss_calibration.rolling ~calibrator ~used_boot_offset_ms
           ~used_ingame_offset ~used_csf_offset)
        ?on_hits:(report_origins ~log ~label plan miss)
        miss.observation

(* A miss in the Safari Zone: no Spore there, the plan's own turns. *)
let calibration_catch ~log (plan : P.t) =
  match (plan.encounter_method, plan.catch_mode) with
  | Safari _, Catch_policy { policy; _ } -> fun ~species:_ -> Some policy
  | _ ->
      fun ~species ->
        Wild_calibration_catch.policy ~opening:plan.calibration_catch ~log
          ~ball:plan.capture.ball ~species ()

let safari_targets =
  [ "chansey"; "exeggcute"; "kangaskhan"; "rhyhorn"; "tauros" ]

let still_needed ~log ~open_stage species =
  match open_stage species with
  | Ok stage -> stage <> None
  | Error why ->
      log
        (Printf.sprintf "Wild RNG: whether %s is still needed is not known: %s."
           species why);
      false

let keeps_shiny ~log ~open_stage (plan : P.t) species =
  match plan.encounter_method with
  | Safari _ ->
      species = Capture_plan.target_name plan.capture.target
      || List.mem species safari_targets
         && still_needed ~log ~open_stage species
  | Grass | Surf | Good_rod | Super_rod -> true

let live_calibrated_game_steps ~log ?(reset_mode = Rng_reset.Mgba) ?persistence
    ?max_rare_candies ~open_stage (plan : P.t) (tgt : WT.t) :
    Wild_rng.game_steps =
  let is_switch = plan.frame_model = "switch" in
  let find_target ~boot_offset_ms ~ingame_offset ~csf_offset ~exclude_targets =
    let p = { plan with boot_offset_ms; ingame_offset } in
    let advance_parity = Rng_miss_calibration.locked_parity persistence in
    P.target ~exclude_targets ?advance_parity ~csf_offset p
    |> Result.map rng_target_of_wild
  in
  let on_exclude =
    if is_switch then
      Rng_miss_calibration.persist_exclusion ~log ~label:"Wild RNG" persistence
    else ignore
  in
  Cal.make ~log
    ?initial_csf_offset:(Rng_miss_calibration.saved_csf persistence)
    ~excluded:(Rng_miss_calibration.saved_exclusions persistence)
    ~on_exclude
    ~read_summary:(Unown_catch.check_caught plan)
    ~read_foe:(Wild_foe.read plan)
    ~calibrator:
      (Rng_miss_calibration.carried_calibrator persistence
         ~used_boot_offset_ms:plan.boot_offset_ms
         ~used_ingame_offset:plan.ingame_offset)
    {
      prefix = "Wild RNG";
      is_switch;
      total_attempts = plan.capture.max_encounters;
      cal_ball_row = plan.cal_ball_row;
      capture = plan.capture;
      catch_mode = plan.catch_mode;
      visual_shiny_check = plan.visual_shiny_check;
      keeps_shiny = keeps_shiny ~log ~open_stage plan;
      keep_plain = plan.keep_plain;
      initial_boot_offset_ms = plan.boot_offset_ms;
      initial_ingame_offset = plan.ingame_offset;
      calibration_catch = calibration_catch ~log plan;
      initial_target = rng_target_of_wild tgt;
      find_target;
      find_encounter =
        find_encounter ~log ~reset_mode ~encounter_method:plan.encounter_method
          ~fishing_resets:(ref 0);
      reset_mode;
      calibrate_miss =
        calibrate_wild_miss ~log plan ~is_switch ?persistence ?max_rare_candies;
    }
