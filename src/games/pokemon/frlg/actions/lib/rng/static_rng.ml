module J = Json_field
module R = Frlg_rng
module T = Frlg_rng.Rng_timings
module W = Wild_rng_plan

type trigger = Static_encounter_presses.trigger =
  | Talk
  | Poke_flute
  | Walk_up
  | Talk_then_a
  | Give_sapphire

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
  shiny_ball_row : int option;
  trigger : trigger;
  chipper : Catch_chip_plan.chipper option;
  max_rare_candies : int;
}

type outcome = {
  end_ : Wild_rng.end_;
  attempts : int;
  capture : Capture.result option;
}

let max_boot_offset_ms = 10000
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

(* ["shiny_ball_row": "cal"]: the shiny's catch throws the cal_ball_row ball. *)
let read_shiny_ball_row ~where ~cal_ball_row ~park_on_shiny args =
  match J.string_opt ~where "shiny_ball_row" args with
  | Error e -> Error e
  | Ok None -> Ok None
  | Ok (Some "cal") when park_on_shiny ->
      J.error "%sshiny_ball_row catches the shiny park_on_shiny parks" where
  | Ok (Some "cal") -> Ok (Some cal_ball_row)
  | Ok (Some other) -> J.error "%sshiny_ball_row %S is not \"cal\"" where other

(* Fields read last first, as the decoder that raised read them: same error. *)
let read ~options ~(fallback : W.trainer_ids) ~default_frame_model ~where args =
  let* (min_advance, max_advance), attempts, capture, frame_model, catch_mode =
    read_first ~options ~default_frame_model ~where args
  in
  let opt name ~low ~high = W.opt_int ~where ~default:0 ~low ~high name args in
  let* max_rare_candies = Calibration_candies.read ~where ~options args in
  let* chipper = Catch_slots.chipper ~where args in
  let* trigger = Static_encounter_presses.read_trigger ~where args in
  let* park_on_shiny = J.bool_or ~where ~default:false "park_on_shiny" args in
  let* cal_ball_row = W.resolved_cal_ball_row ~where ~options args in
  let* shiny_ball_row =
    read_shiny_ball_row ~where ~cal_ball_row ~park_on_shiny args
  in
  let* visual_shiny_check = W.visual_shiny_check ~where ~frame_model args in
  let most = W.max_ingame_offset and boot = max_boot_offset_ms in
  let* ingame_offset = opt "ingame_offset" ~low:(-most) ~high:most in
  let* seed_shift = opt "seed_shift" ~low:0 ~high:W.max_id in
  let* boot_offset_ms = opt "boot_offset_ms" ~low:(-boot) ~high:boot in
  let* seeds = J.string_opt ~where "seeds" args in
  let* sid = W.resolved_id ~where ~options ~fallback:fallback.sid "sid" args in
  let* tid = W.resolved_id ~where ~options ~fallback:fallback.tid "tid" args in
  let+ species, listed = Static_targets.arg ~options ~where args in
  {
    species;
    tid;
    sid;
    seeds = W.seeds_or_default ~options frame_model seeds;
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
    shiny_ball_row;
    trigger = Option.value ~default:trigger listed;
    chipper;
    max_rare_candies;
  }

let decode ?(options = Run_options.none) ?(fallback = W.no_trainer_ids)
    ?(default_frame_model = W.default_frame_model) args =
  Action_args.decode ~action:"static_rng"
    (read ~options ~fallback ~default_frame_model)
    args

let press_sequence = Static_encounter_presses.press_sequence

let apply_calibration (entry : R.Switch_rng_calibration.entry) p =
  let ingame =
    R.Switch_rng_calibration.ingame_offset entry (press_sequence p.trigger)
  in
  {
    p with
    boot_offset_ms = p.boot_offset_ms + entry.boot_offset_ms;
    seed_shift = (p.seed_shift + entry.seed_shift) land W.seed_mask;
    ingame_offset = p.ingame_offset + ingame;
  }

let target ?(exclude_targets = []) ?advance_parity ?csf_offset p =
  let* delays, seeds =
    W.seed_column_of ~seeds:p.seeds ~seed_shift:p.seed_shift
  in
  let* raw =
    Option.to_result
      ~none:("unknown frame_model " ^ p.frame_model)
      (W.find_frame_model p.frame_model)
  in
  let model, calibrations =
    Frame_model_calibration.calibrated_model ~boot_offset_ms:p.boot_offset_ms
      ~ingame_offset:p.ingame_offset ?csf_offset raw
  in
  let none =
    Printf.sprintf "no shiny static %s in %s at advances %d..%d" p.species
      p.seeds p.min_advance p.max_advance
  in
  Option.to_result ~none
    (R.Gift_target.find ~calibrations
       ~timing:(Static_encounter_presses.timing p.trigger)
       ~exclude_targets ?advance_parity
       ~roaming:(Static_encounter_presses.roaming p.trigger)
       model ~delays ~seeds ~tid_xor_sid:(p.tid lxor p.sid)
       ~min_advance:p.min_advance ~max_advance:p.max_advance)

let find_encounter ~log ?(reset_mode = Rng_reset.Mgba)
    ?(find_battle = Wild_rng_steps.battle_shows) ~trigger timings () =
  log "Static RNG: resetting for blind presses.";
  Rng_reset.reset_and_submit ~log reset_mode
    (Static_encounter_presses.blind_presses ~trigger timings);
  find_battle ()

let live_game_steps ~log ?(reset_mode = Rng_reset.Mgba) ?on_miss ~timings
    (plan : plan) : Wild_rng.game_steps =
  let show_counters = Watch_report.counters in
  let find_encounter =
    find_encounter ~log ~reset_mode ~trigger:plan.trigger timings
  in
  {
    catch = Wild_rng_steps.legacy_catch ~log ~show_counters ~find_encounter;
    policy_catch =
      Wild_rng_steps.policy_catch_for ~log ~reset_mode ~find_encounter ?on_miss
        ~catch_mode:plan.catch_mode ~visual_shiny_check:plan.visual_shiny_check
        plan.capture;
    summary_at = Wild_rng_steps.star_at ~log ~species:plan.species;
    keep_plain = false;
    log;
    show_counters;
  }

(* A roamer's miss is searched with its IVs (Rng_miss_calibration.Roamer). *)
let miss_encounter trigger : Rng_miss_calibration.encounter =
  if Static_encounter_presses.roaming trigger then Roamer else Method1

let miss_target (plan : plan) (target : Rng_calibrated_steps.rng_target) :
    Rng_miss_calibration.target =
  {
    seeds = plan.seeds;
    seed_shift = plan.seed_shift;
    seed = target.seed;
    delay_ms = target.table_delay_ms;
    advance = target.advance;
  }

let calibrate_miss ~log ~persistence (plan : plan) ~label ~slot
    ~(target : Rng_calibrated_steps.rng_target) ~calibrator ~used_boot_offset_ms
    ~used_ingame_offset ~used_csf_offset
    (miss : Rng_miss_calibration.summary_miss) =
  Rng_candy_refinement.calibrate ~log ~label ~species:plan.species
    ~encounter:(miss_encounter plan.trigger)
    ~target:(miss_target plan target) ?persistence
    ?candies:
      (Rng_candy_refinement.live ~log ~species:plan.species
         ~max_rare_candies:plan.max_rare_candies ~slot)
    (Rng_miss_calibration.rolling ~calibrator ~used_boot_offset_ms
       ~used_ingame_offset ~used_csf_offset)
    miss.observation

let live_calibrated_game_steps ~log ?(reset_mode = Rng_reset.Mgba) ?persistence
    ?find_battle (plan : plan) (tgt : R.Gift_target.t) : Wild_rng.game_steps =
  let is_switch = plan.frame_model = "switch" in
  let { species; chipper; _ } : plan = plan in
  let of_gift = Static_targets.rng_target ~log ~species ~chipper in
  let miss_policy () =
    Static_targets.miss_catch ~log ~species ~chipper ~catch_mode:plan.catch_mode
      (W.throw_only_policy plan.capture)
  in
  let find_target ~boot_offset_ms ~ingame_offset ~csf_offset ~exclude_targets =
    let p = { plan with boot_offset_ms; ingame_offset } in
    let advance_parity = Rng_miss_calibration.locked_parity persistence in
    target ~exclude_targets ?advance_parity ~csf_offset p |> Result.map of_gift
  in
  let miss_history = if is_switch then persistence else None in
  let calibrate_miss = calibrate_miss ~log ~persistence:miss_history plan in
  let initial_csf_offset = Rng_miss_calibration.saved_csf persistence in
  let calibrator =
    Rng_miss_calibration.carried_calibrator persistence
      ~used_boot_offset_ms:plan.boot_offset_ms
      ~used_ingame_offset:plan.ingame_offset
  in
  Rng_calibrated_steps.make ~log ?initial_csf_offset ~calibrator
    ?shiny_ball_row:plan.shiny_ball_row
    {
      prefix = "Static RNG";
      is_switch;
      total_attempts = plan.attempts;
      cal_ball_row = plan.cal_ball_row;
      capture = plan.capture;
      catch_mode = plan.catch_mode;
      visual_shiny_check = plan.visual_shiny_check;
      keeps_shiny = Fun.const true;
      keep_plain = false;
      initial_boot_offset_ms = plan.boot_offset_ms;
      initial_ingame_offset = plan.ingame_offset;
      calibration_catch = (fun ~species:_ -> Some (miss_policy ()));
      initial_target = of_gift tgt;
      find_target;
      find_encounter =
        find_encounter ~log ~reset_mode ?find_battle ~trigger:plan.trigger;
      reset_mode;
      calibrate_miss;
    }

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
      if n < attempts && Wild_rng.is_miss r.end_ then loop (n + 1)
      else { end_ = r.end_; attempts = n; capture = r.capture }
    in
    loop 1

let failure_code = function
  | Wild_rng.Shiny | Plain_kept | Star_in_doubt -> None
  | Not_shiny -> Some "static_rng_not_shiny"
  | Not_shiny_intro -> Some "static_rng_not_shiny_intro"
  | Shiny_not_kept _ -> Some "static_rng_shiny_not_kept"
  | Catch_paused _ -> Some "static_rng_catch_paused"
  | Capture_ended e -> Some ("static_rng_" ^ Capture.end_name e)
  | Party_full -> Some "static_rng_party_full"
  | Shiny_needs_takeover _ -> Some Pokemon_engine.needs_takeover_code
  | Shiny_lost _ -> Some "static_rng_shiny_lost"

let message r =
  let after = Printf.sprintf "after %d attempt(s)" r.attempts in
  match r.end_ with
  | Wild_rng.Shiny ->
      Printf.sprintf "Static RNG: the catch is shiny (attempt %d)." r.attempts
  | Plain_kept -> "Static RNG: the catch is PLAIN, not shiny, and kept."
  | Star_in_doubt ->
      "Static RNG: the catch is kept, but its intro read as shiny and its \
       summary shows no star."
  | Not_shiny -> "Static RNG: the catch is not shiny " ^ after ^ "."
  | Shiny_not_kept foe -> "Static RNG: a possible shiny " ^ foe ^ " was left."
  | Not_shiny_intro ->
      "Static RNG: battle intro was not shiny " ^ after ^ "; skipped catch."
  | Catch_paused reason -> "Static RNG: catch paused for user: " ^ reason ^ "."
  | Capture_ended e ->
      "Static RNG: the capture ended " ^ Capture.end_name e ^ "."
  | Party_full ->
      "Static RNG: the party is full; the catch's summary needs a slot."
  | Shiny_needs_takeover why -> "Static RNG: shiny left for a person: " ^ why
  | Shiny_lost why -> "Static RNG: the last attempt's shiny was lost: " ^ why
