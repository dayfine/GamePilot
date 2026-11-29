module J = Json_field
module M = Menu_input
module R = Frlg_rng
module T = Frlg_rng.Rng_timings
module W = Wild_rng_plan

type plan = {
  species : string;
  tid : int;
  sid : int;
  seeds : string;
  boot_offset_ms : int;
  seed_shift : int;
  ingame_offset : int;
  frame_model : string;
  min_advance : int;
  max_advance : int;
  attempts : int;
  capture : Capture_plan.t;
  catch_mode : W.catch_mode;
  visual_shiny_check : bool;
  cal_ball_row : int;
  park_on_shiny : bool;
}

type outcome = {
  end_ : Wild_rng.end_;
  attempts : int;
  capture : Capture.result option;
}

let max_boot_offset_ms = 10000
let static_menu_hold_ms = 200
let static_menu_release_ms = 300
let static_interact_release_ms = 800
let static_mash_a_ms = 1000
let ( let* ) = Result.bind
let ( let+ ) = J.( let+ )

(* What [read] reads before the record's own fields, in this order. *)
let read_first ~options ~default_frame_model ~where args =
  let* advances = W.advances ~where args in
  let* attempts = W.resolved_attempts ~where ~options args in
  let* c = Capture_plan.read ~where args in
  let capture = { c with max_encounters = 1; catches = 1 } in
  let capture = Capture_plan.apply_options options capture in
  let* model = W.frame_model ~default:default_frame_model ~where args in
  let+ mode = W.catch_mode ~where ~options capture args in
  (advances, attempts, capture, model, mode)

(* The record's fields are read last field first, as the decoder that raised
   read them: args with two bad fields report the same one. *)
let read ~options ~(fallback : W.trainer_ids) ~default_frame_model ~where args =
  let* (min_advance, max_advance), attempts, capture, frame_model, catch_mode =
    read_first ~options ~default_frame_model ~where args
  in
  let opt name ~low ~high = W.opt_int ~where ~default:0 ~low ~high name args in
  let* park_on_shiny = J.bool_or ~where ~default:false "park_on_shiny" args in
  let* cal_ball_row = W.resolved_cal_ball_row ~where ~options args in
  let* visual_shiny_check =
    W.visual_shiny_check ~where ~frame_model ~catch_mode args
  in
  let most = W.max_ingame_offset and boot = max_boot_offset_ms in
  let* ingame_offset = opt "ingame_offset" ~low:(-most) ~high:most in
  let* seed_shift = opt "seed_shift" ~low:0 ~high:W.max_id in
  let* boot_offset_ms = opt "boot_offset_ms" ~low:(-boot) ~high:boot in
  let* seeds = J.string_opt ~where "seeds" args in
  let* sid = W.resolved_id ~where ~options ~fallback:fallback.sid "sid" args in
  let* tid = W.resolved_id ~where ~options ~fallback:fallback.tid "tid" args in
  let+ species = J.string ~where "species" args in
  {
    species;
    tid;
    sid;
    seeds = Option.value ~default:(W.default_seeds_for_model frame_model) seeds;
    boot_offset_ms;
    seed_shift;
    ingame_offset;
    frame_model;
    min_advance;
    max_advance;
    attempts;
    capture;
    catch_mode;
    visual_shiny_check;
    cal_ball_row;
    park_on_shiny;
  }

let decode ?(options = Run_options.none) ?(fallback = W.no_trainer_ids)
    ?(default_frame_model = W.default_frame_model) args =
  Action_args.decode ~action:"static_rng"
    (read ~options ~fallback ~default_frame_model)
    args

let apply_calibration (entry : R.Switch_rng_calibration.entry) p =
  {
    p with
    boot_offset_ms = p.boot_offset_ms + entry.boot_offset_ms;
    seed_shift = (p.seed_shift + entry.seed_shift) land W.seed_mask;
    ingame_offset = p.ingame_offset + entry.ingame_offset;
  }

let target ?(exclude_targets = []) p =
  let* delays, seeds =
    W.seed_column_of ~seeds:p.seeds ~seed_shift:p.seed_shift
  in
  let* raw =
    Option.to_result
      ~none:("unknown frame_model " ^ p.frame_model)
      (W.find_frame_model p.frame_model)
  in
  let model, calibrations =
    W.calibrated_model ~boot_offset_ms:p.boot_offset_ms
      ~ingame_offset:p.ingame_offset raw
  in
  let none =
    Printf.sprintf "no shiny static %s in %s at advances %d..%d" p.species
      p.seeds p.min_advance p.max_advance
  in
  Option.to_result ~none
    (R.Gift_target.find ~calibrations ~timing:T.static ~exclude_targets model
       ~delays ~seeds ~tid_xor_sid:(p.tid lxor p.sid) ~min_advance:p.min_advance
       ~max_advance:p.max_advance)

(* Open Start menu, wait the remaining in-game delay, close Start menu, talk to
   the static encounter, and mash A for 1 s to clear cry dialogue. *)
let static_presses (t : T.t) =
  let wait_ms = max 0 (t.ingame_delay_ms - T.static_fixed_duration_ms) in
  let mash_count = static_mash_a_ms / (M.tap_hold_ms + M.tap_release_ms) in
  let mash_tap =
    M.hold ~hold_ms:M.tap_hold_ms ~cooldown_ms:M.tap_release_ms Wire.A
  in
  [
    M.hold ~hold_ms:static_menu_hold_ms ~cooldown_ms:static_menu_release_ms
      Wire.Start;
    Wire.Wait { wait_ms };
    M.hold ~hold_ms:static_menu_hold_ms ~cooldown_ms:static_menu_release_ms
      Wire.B;
    M.hold ~hold_ms:static_menu_hold_ms ~cooldown_ms:static_interact_release_ms
      Wire.A;
  ]
  @ List.init mash_count (fun _ -> mash_tap)

let blind_presses t = Wild_rng_steps.title_presses t @ static_presses t

let find_encounter ~log ?(reset_mode = Rng_reset.Mgba) timings () =
  log "Static RNG: resetting for blind presses.";
  Rng_reset.reset_and_submit ~log reset_mode (blind_presses timings);
  match
    Effects.await ~timeout_ms:Wild_rng_steps.battle_timeout_ms
      Frlg_readers.Battle_screen.battle_shows
  with
  | Holds _ -> true
  | Timeout -> false

let live_game_steps ~log ?(reset_mode = Rng_reset.Mgba)
    ?(on_miss = fun ~party:_ -> ()) ~timings (plan : plan) : Wild_rng.game_steps
    =
  let show_counters = Watch_report.counters in
  let find_encounter = find_encounter ~log ~reset_mode timings in
  {
    catch = Wild_rng_steps.legacy_catch ~log ~show_counters ~find_encounter;
    policy_catch =
      Wild_rng_steps.policy_catch_for ~log ~find_encounter ~on_miss
        ~catch_mode:plan.catch_mode ~visual_shiny_check:plan.visual_shiny_check
        plan.capture;
    shiny_at = (fun slot -> Wild_rng_steps.shiny_at ~log ~slot);
    log;
    show_counters;
  }

let rng_target_of_gift (tgt : R.Gift_target.t) : Rng_calibrated_steps.rng_target
    =
  {
    seed = tgt.seed;
    table_delay_ms = tgt.table_delay_ms;
    advance = tgt.advance;
    timings = tgt.timings;
    description = R.Gift_target.describe tgt;
  }

let live_calibrated_game_steps ~log ?(reset_mode = Rng_reset.Mgba) (plan : plan)
    (tgt : R.Gift_target.t) : Wild_rng.game_steps =
  let is_switch = plan.frame_model = "switch" in
  let find_target ~boot_offset_ms ~ingame_offset ~exclude_targets =
    let p = { plan with boot_offset_ms; ingame_offset } in
    Result.map rng_target_of_gift (target ~exclude_targets p)
  in
  let calibrate_miss ~label ~(target : Rng_calibrated_steps.rng_target)
      ~calibrator ~used_boot_offset_ms ~used_ingame_offset
      (miss : Rng_miss_calibration.summary_miss) =
    let timing : Rng_miss_calibration.target =
      {
        seeds = plan.seeds;
        seed_shift = plan.seed_shift;
        seed = target.seed;
        delay_ms = target.table_delay_ms;
        advance = target.advance;
      }
    in
    let persistence =
      if is_switch then Some Rng_miss_calibration.{ path = None } else None
    in
    Rng_miss_calibration.report_and_calibrate ~log ~label ~species:plan.species
      ~encounter:Method1 ~target:timing ?persistence
      (Rolling { calibrator; used_boot_offset_ms; used_ingame_offset })
      miss.observation
  in
  Rng_calibrated_steps.make ~log
    {
      prefix = "Static RNG";
      is_switch;
      total_attempts = plan.attempts;
      cal_ball_row = plan.cal_ball_row;
      capture = plan.capture;
      catch_mode = plan.catch_mode;
      visual_shiny_check = plan.visual_shiny_check;
      initial_boot_offset_ms = plan.boot_offset_ms;
      initial_ingame_offset = plan.ingame_offset;
      initial_target = rng_target_of_gift tgt;
      find_target;
      find_encounter = find_encounter ~log ~reset_mode;
      calibrate_miss;
    }

let calibrate_park_miss ~log ~party (pc : Wild_rng.policy_catch_steps) =
  match Menu_input.run (fun () -> pc.on_miss ~party) with
  | Ok () -> ()
  | Error cause ->
      log
        ("Static RNG: calibration skipped: "
        ^ Pokemon_engine.Failure.cause_to_string cause)

let rec park_attempt ~log ~party ~left (pc : Wild_rng.policy_catch_steps) detect
    =
  if left <= 0 then Error "Static RNG: no shiny battle in the attempt budget."
  else if not (pc.find_encounter ()) then
    Error "Static RNG: could not enter the encounter."
  else
    let module Shiny = Frlg_readers.Shiny_encounter_reader in
    let reading = detect () in
    log ("Static RNG: " ^ Shiny.format_reading reading);
    match reading.verdict with
    | Shiny.Shiny -> Ok "Static RNG: shiny encounter parked at turn 1."
    | Shiny.Not_shiny ->
        calibrate_park_miss ~log ~party pc;
        park_attempt ~log ~party ~left:(left - 1) pc detect
    | Shiny.Unknown -> park_attempt ~log ~party ~left:(left - 1) pc detect

let park_shiny (steps : Wild_rng.game_steps) ~attempts ~party =
  match steps.policy_catch with
  | Some ({ detect_shiny = Some detect; _ } as pc) ->
      park_attempt ~log:steps.log ~party ~left:attempts pc detect
  | _ -> Error "Static RNG: parking on a shiny needs visual_shiny_check."

let is_retryable = function
  | Wild_rng.Not_shiny | Wild_rng.Not_shiny_intro -> true
  | _ -> false

let run game_steps ~attempts (plan : Capture_plan.t) ~party =
  if party >= Capture.party_size then
    { end_ = Wild_rng.Party_full; attempts = 0; capture = None }
  else
    let single_plan = { plan with max_encounters = 1 } in
    let rec loop n =
      let r =
        Wild_rng.run ~label:"Static RNG" ~attempt:n ~total:attempts game_steps
          single_plan ~party
      in
      if n < attempts && is_retryable r.end_ then loop (n + 1)
      else { end_ = r.end_; attempts = n; capture = r.capture }
    in
    loop 1

let failure_code = function
  | Wild_rng.Shiny -> None
  | Not_shiny -> Some "static_rng_not_shiny"
  | Not_shiny_intro -> Some "static_rng_not_shiny_intro"
  | Catch_paused _ -> Some "static_rng_catch_paused"
  | Capture_ended e -> Some ("static_rng_" ^ Capture.end_name e)
  | Party_full -> Some "static_rng_party_full"

let message r =
  match r.end_ with
  | Wild_rng.Shiny ->
      Printf.sprintf "Static RNG: the catch is shiny (attempt %d)." r.attempts
  | Not_shiny ->
      Printf.sprintf "Static RNG: the catch is not shiny after %d attempt(s)."
        r.attempts
  | Not_shiny_intro ->
      Printf.sprintf
        "Static RNG: battle intro was not shiny after %d attempt(s); skipped \
         catch."
        r.attempts
  | Catch_paused reason -> "Static RNG: catch paused for user: " ^ reason ^ "."
  | Capture_ended e ->
      "Static RNG: the capture ended " ^ Capture.end_name e ^ "."
  | Party_full ->
      "Static RNG: the party is full; the catch's summary needs a slot."
