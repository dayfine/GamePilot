module J = Json_field
module M = Menu_input
module R = Frlg_rng
module T = Frlg_rng.Rng_timings

type plan = {
  species : string;
  dialog : Gift_dialog.t;
  prize_row : int;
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
  max_rare_candies : int;
  min_seed_ms : int;
}

type game_steps = {
  claim_prize : unit -> bool;
  shiny_at : int -> bool;
  log : string -> unit;
  show_counters : Wire.Watch.counter list -> unit;
}

type end_ = Shiny | Not_shiny | Claim_failed | Party_full
type outcome = { end_ : end_; attempts : int }

let ( let* ) = Result.bind
let ( let+ ) = J.( let+ )

let parse_prize_row_string ~where s =
  match int_of_string_opt (String.trim s) with
  | Some n -> Ok n
  | None ->
      J.error "%sprize_row is %S, not a prize row (0-%d)" where s
        (Game_corner.prize_slots - 1)

let raw_prize_row ~where args =
  match J.find "prize_row" args with
  | Some (`Int n) -> Ok n
  | Some (`String s) -> parse_prize_row_string ~where s
  | Some _ -> J.error "%sprize_row is not an integer or string" where
  | None -> J.error "%smissing prize_row" where

let prize_row ~where args =
  let* raw = raw_prize_row ~where args in
  if raw < 0 || raw >= Game_corner.prize_slots then
    J.error "%sprize_row is %d, not 0..%d" where raw
      (Game_corner.prize_slots - 1)
  else Ok raw

(* The Game Corner's: [prize_row] read before [species], as before dialogs. *)
let prize_counter ~where args species =
  let* row = prize_row ~where args in
  let+ species = species in
  (species, Gift_dialog.Prize_counter, row)

(* The plan's [dialog] (default the Game Corner's prize counter, the one that
   reads [prize_row]) and [species]. *)
let plan_dialog ~where args =
  let* name = J.string_opt ~where "dialog" args in
  let species = J.string ~where "species" args in
  match Option.map (fun n -> (n, Gift_dialog.of_string n)) name with
  | None | Some (_, Some Prize_counter) -> prize_counter ~where args species
  | Some (_, Some dialog) ->
      let+ species = species in
      (species, dialog, 0)
  | Some (n, None) -> J.error "%sdialog is %s, not a gift dialog" where n

(* The species, its dialog and prize row: the gift a [species_option] names
   ({!Gift_targets.arg}), else the plan's, read as before dialogs. *)
let species_and_dialog ~options ~where args =
  let* key = J.string_opt ~where "species_option" args in
  if Option.is_none key then plan_dialog ~where args
  else
    let* species, gift = Gift_targets.arg ~options ~where args in
    match gift with
    | Some gift ->
        Ok (species, Gift_targets.dialog gift, Gift_targets.prize_row gift)
    | None -> plan_dialog ~where args

(* The record's fields are read last field first, the order in which the
   decoder that raised read them, so args with two bad fields report the same
   one. *)
let read ~options ~(fallback : Wild_rng_plan.trainer_ids) ~default_frame_model
    ~where args =
  let module W = Wild_rng_plan in
  let* min_advance, max_advance = W.advances ~where args in
  let* model = W.frame_model ~default:default_frame_model ~where args in
  let* attempts = W.resolved_attempts ~where ~options args in
  let* ingame_offset =
    W.opt_int ~where ~default:0 ~low:(-W.max_ingame_offset)
      ~high:W.max_ingame_offset "ingame_offset" args
  in
  let* seed_shift =
    W.opt_int ~where ~default:0 ~low:0 ~high:W.max_id "seed_shift" args
  in
  let* seeds = J.string_opt ~where "seeds" args in
  let* max_rare_candies = Calibration_candies.read ~where ~options args in
  let* min_seed_ms =
    W.opt_int ~where ~default:0 ~low:0 ~high:max_int "min_seed_ms" args
  in
  let* sid = W.resolved_id ~where ~options ~fallback:fallback.sid "sid" args in
  let* tid = W.resolved_id ~where ~options ~fallback:fallback.tid "tid" args in
  let+ species, dialog, prize_row = species_and_dialog ~options ~where args in
  {
    species;
    dialog;
    prize_row;
    tid;
    sid;
    seeds = W.seeds_or_default ~options model seeds;
    boot_offset_ms = 0;
    seed_shift;
    ingame_offset;
    frame_model = model;
    min_advance;
    max_advance;
    attempts;
    max_rare_candies;
    min_seed_ms;
  }

let decode ?(options = Run_options.none)
    ?(fallback = Wild_rng_plan.no_trainer_ids)
    ?(default_frame_model = Wild_rng_plan.default_frame_model) args =
  Action_args.decode ~action:"gift_rng"
    (read ~options ~fallback ~default_frame_model)
    args

let decode_non_shiny ?(options = Run_options.none) args =
  Action_args.decode ~action:"gift_rng" (species_and_dialog ~options) args

let apply_calibration (entry : R.Switch_rng_calibration.entry) p =
  {
    p with
    boot_offset_ms = p.boot_offset_ms + entry.boot_offset_ms;
    seed_shift = (p.seed_shift + entry.seed_shift) land Wild_rng_plan.seed_mask;
    ingame_offset =
      p.ingame_offset
      + R.Switch_rng_calibration.ingame_offset entry
          (Gift_dialog.press_sequence p.dialog);
  }

let target ?csf_offset p =
  let* delays, seeds =
    Wild_rng_plan.seed_column_of ~seeds:p.seeds ~seed_shift:p.seed_shift
  in
  let* model =
    Option.to_result
      ~none:("unknown frame_model " ^ p.frame_model)
      (Wild_rng_plan.find_frame_model p.frame_model)
  in
  let model, calibrations =
    Frame_model_calibration.calibrated_model ~boot_offset_ms:p.boot_offset_ms
      ~ingame_offset:p.ingame_offset ?csf_offset model
  in
  let none =
    Printf.sprintf "no shiny gift %s in %s at advances %d..%d" p.species p.seeds
      p.min_advance p.max_advance
  in
  Option.to_result ~none
    (R.Gift_target.find ~calibrations
       ~timing:(Gift_dialog.timing p.dialog)
       ~min_delay_ms:p.min_seed_ms model ~delays ~seeds
       ~tid_xor_sid:(p.tid lxor p.sid) ~min_advance:p.min_advance
       ~max_advance:p.max_advance)

let dialog_presses ~dialog ~prize_row t =
  Wild_rng_steps.title_presses t @ Gift_dialog.presses dialog ~prize_row t

let blind_presses ~prize_row t =
  dialog_presses ~dialog:Gift_dialog.Prize_counter ~prize_row t

(* The fork's MINUS press, 200 ms then 800 ms, as Egg_held_phase_steps': on
   the Bicycle registered on SELECT. *)
let bike_on = [ M.hold ~hold_ms:200 ~cooldown_ms:800 Wire.Select ]

(* An egg (the Water Labyrinth's) is hatched below the gentleman before its
   Summary can show a star: no hatch (no egg given, as when the lead's
   friendship is under 255) fails the claim. *)
let hatch_egg ~log =
  ignore (Effects.submit bike_on : Wire.batch_done);
  let hatched =
    Egg_hatch_ride.ride ~log ~course:Egg_hatch_ride.water_labyrinth
      ~max_steps:Egg_hatch_ride.water_labyrinth_max_steps ()
  in
  if not hatched then
    log
      "Gift RNG: no egg hatched; the gentleman gives it only when the party's \
       lead is at friendship 255.";
  hatched

let execute_claim ~log ~reset_mode (plan : plan) timings =
  Rng_reset.reset_and_submit ~log reset_mode
    (dialog_presses ~dialog:plan.dialog ~prize_row:plan.prize_row timings);
  M.mash Wire.B (Gift_dialog.mash_ms plan.dialog);
  M.settle_back ~label:"gift rng prize" ~log;
  if Gift_dialog.is_egg plan.dialog then hatch_egg ~log else true

let attempt_label ~attempt ~total =
  Printf.sprintf "Gift RNG (attempt %d/%d)" !attempt total

let next_gift_target ~attempt ~plan ~cal ~current_target =
  incr attempt;
  if !attempt = 1 then Ok !current_target
  else
    target
      ~csf_offset:(Gift_calibration.csf_offset cal)
      {
        plan with
        boot_offset_ms = Gift_calibration.boot_offset_ms cal;
        ingame_offset = Gift_calibration.ingame_offset cal;
      }

let calibrate_miss ~log ~label ~is_switch ?persistence (plan : plan) cal ~slot
    ~(tgt : R.Gift_target.t) obs =
  let target : Rng_miss_calibration.target =
    {
      seeds = plan.seeds;
      seed_shift = plan.seed_shift;
      seed = tgt.seed;
      delay_ms = tgt.table_delay_ms;
      advance = tgt.advance;
    }
  in
  let persistence = if is_switch then persistence else None in
  Gift_calibration.record ~log ~label ~species:plan.species ~target ?persistence
    ~max_rare_candies:plan.max_rare_candies ~slot cal obs

(* The Summary's star; a miss's reading goes to the calibration. *)
let summary_shiny ~log ~label ~is_switch ?persistence plan cal current_target
    slot =
  match
    Wild_rng_steps.check_summary ~log ~species:plan.species ~slot
      ~read_miss:is_switch
  with
  | `Shiny -> true
  | `Not_shiny None -> false
  | `Not_shiny (Some (miss : Rng_miss_calibration.summary_miss)) ->
      cal :=
        calibrate_miss ~log ~label:(label ()) ~is_switch ?persistence plan !cal
          ~slot ~tgt:!current_target miss.observation;
      false

(* A claim whose dialog fell out of step gives nothing (the YES/NO taken as
   NO): with no party, slot 1 is a miss to reset from, not a Summary to read. *)
let calibrated_shiny_at ~log ~label ~is_switch ?persistence plan cal
    current_target slot =
  if slot = 1 && not (Party_actions.has_party ~log) then (
    log (label () ^ ": no Pokemon received (a press dropped); a miss.");
    false)
  else
    summary_shiny ~log ~label ~is_switch ?persistence plan cal current_target
      slot

let start_calibration ?persistence (plan : plan) =
  Gift_calibration.start ?persistence ~frame_model:plan.frame_model
    ~boot_offset_ms:plan.boot_offset_ms ~ingame_offset:plan.ingame_offset ()

let live_game_steps ~log ?(reset_mode = Rng_reset.Mgba) ?persistence
    (plan : plan) initial_target =
  let cal = ref (start_calibration ?persistence plan) in
  let current_target = ref initial_target in
  let attempt = ref 0 and total = max 1 plan.attempts in
  let is_switch = plan.frame_model = "switch" in
  let label () = attempt_label ~attempt ~total in
  let claim_prize () =
    match next_gift_target ~attempt ~plan ~cal:!cal ~current_target with
    | Error e ->
        log (label () ^ ": failed to recompute target: " ^ e);
        false
    | Ok tgt ->
        current_target := tgt;
        log (label () ^ ": " ^ R.Gift_target.describe tgt ^ ".");
        execute_claim ~log ~reset_mode plan tgt.timings
  in
  let shiny_at =
    calibrated_shiny_at ~log ~label ~is_switch ?persistence plan cal
      current_target
  in
  { claim_prize; shiny_at; log; show_counters = Watch_report.counters }

let report game_steps ~attempt ~total phase =
  game_steps.show_counters (Wild_rng.watch_counters ~attempt ~total ~phase)

let check_shiny game_steps ~attempt ~total ~slot =
  report game_steps ~attempt ~total "summary";
  if game_steps.shiny_at slot then (
    report game_steps ~attempt ~total "shiny";
    Shiny)
  else Not_shiny

let run_attempt game_steps ~attempt ~total ~slot =
  report game_steps ~attempt ~total "reset";
  if game_steps.claim_prize () then check_shiny game_steps ~attempt ~total ~slot
  else Claim_failed

let run game_steps ~attempts ~party =
  if party >= Capture.party_size then { end_ = Party_full; attempts = 0 }
  else
    let slot = party + 1 in
    let rec loop n =
      if n > attempts then { end_ = Not_shiny; attempts = n - 1 }
      else
        match run_attempt game_steps ~attempt:n ~total:attempts ~slot with
        | Not_shiny -> loop (n + 1)
        | end_ -> { end_; attempts = n }
    in
    loop 1

let failure_code = function
  | Shiny -> None
  | Not_shiny -> Some "gift_rng_not_shiny"
  | Claim_failed -> Some "gift_rng_claim_failed"
  | Party_full -> Some "gift_rng_party_full"

let message r =
  match r.end_ with
  | Shiny ->
      Printf.sprintf "Gift RNG: the claimed prize is shiny (attempt %d)."
        r.attempts
  | Not_shiny ->
      Printf.sprintf
        "Gift RNG: the claimed prize is not shiny after %d attempt(s)."
        r.attempts
  | Claim_failed -> "Gift RNG: prize claim sequence did not complete."
  | Party_full ->
      "Gift RNG: the party is full; the prize's summary needs a slot."
