module C = Gift_calibration
module J = Json_field
module M = Menu_input
module R = Frlg_rng
module W = Wild_rng_plan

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

(* The plan's own [prize_row], if it writes one. *)
let written_prize_row ~where args =
  let max_row = Game_corner.prize_slots - 1 in
  let check raw =
    if raw < 0 || raw > max_row then
      J.error "%sprize_row is %d, not 0..%d" where raw max_row
    else Ok (Some raw)
  in
  match J.find "prize_row" args with
  | None -> Ok None
  | Some (`Int n) -> check n
  | Some (`String s) -> (
      match int_of_string_opt (String.trim s) with
      | Some n -> check n
      | None ->
          J.error "%sprize_row is %S, not a prize row (0-%d)" where s max_row)
  | Some _ -> J.error "%sprize_row is not an integer or string" where

(* The Game Corner's: a written [prize_row] read before [species], as before
   dialogs; else the species's row in the run's game. *)
let prize_counter ~options ~where args species =
  let* written = written_prize_row ~where args in
  let* species = species in
  let+ row =
    match written with
    | Some row -> Ok row
    | None ->
        Result.map_error (( ^ ) where) (Game_corner.prize_row ~options species)
  in
  (species, Gift_dialog.Prize_counter, row)

(* The plan's [dialog] (default the Game Corner's prize counter, the one that
   reads [prize_row]) and [species]. *)
let plan_dialog ~options ~where args =
  let* name = J.string_opt ~where "dialog" args in
  let species = J.string ~where "species" args in
  match Option.map (fun n -> (n, Gift_dialog.of_string n)) name with
  | None | Some (_, Some Prize_counter) ->
      prize_counter ~options ~where args species
  | Some (_, Some dialog) -> Result.map (fun s -> (s, dialog, 0)) species
  | Some (n, None) -> J.error "%sdialog is %s, not a gift dialog" where n

(* The species, its dialog and prize row: the gift a [species_option] names
   ({!Gift_targets.arg}), else the plan's, read as before dialogs. *)
let species_and_dialog ~options ~where args =
  let* key = J.string_opt ~where "species_option" args in
  if Option.is_none key then plan_dialog ~options ~where args
  else
    let* species, gift = Gift_targets.arg ~options ~where args in
    match gift with
    | Some { dialog = Prize_counter; _ } ->
        prize_counter ~options ~where args (Ok species)
    | Some gift -> Ok (species, gift.dialog, 0)
    | None -> plan_dialog ~options ~where args

(* The record's fields are read last field first, the order in which the
   decoder that raised read them, so args with two bad fields report the same
   one. *)
let read ~options ~(fallback : W.trainer_ids) ~default_frame_model ~where args =
  let opt_int ~low ~high name =
    W.opt_int ~where ~default:0 ~low ~high name args
  in
  let* min_advance, max_advance = W.advances ~where args in
  let* frame_model = W.frame_model ~default:default_frame_model ~where args in
  let* attempts = W.resolved_attempts ~where ~options ~kind:Gift args in
  let* ingame_offset =
    opt_int ~low:(-W.max_ingame_offset) ~high:W.max_ingame_offset
      "ingame_offset"
  in
  let* seed_shift = opt_int ~low:0 ~high:W.max_id "seed_shift" in
  let* seeds = J.string_opt ~where "seeds" args in
  let* max_rare_candies = Calibration_candies.read ~where ~options args in
  let* min_seed_ms = opt_int ~low:0 ~high:max_int "min_seed_ms" in
  let* sid = W.resolved_id ~where ~options ~fallback:fallback.sid "sid" args in
  let* tid = W.resolved_id ~where ~options ~fallback:fallback.tid "tid" args in
  let+ species, dialog, prize_row = species_and_dialog ~options ~where args in
  {
    species;
    dialog;
    prize_row;
    tid;
    sid;
    seeds = W.seeds_or_default ~options frame_model seeds;
    boot_offset_ms = 0;
    seed_shift;
    ingame_offset;
    frame_model;
    min_advance;
    max_advance;
    attempts;
    max_rare_candies;
    min_seed_ms;
  }

let decode ?(options = Run_options.none) ?(fallback = W.no_trainer_ids)
    ?(default_frame_model = W.default_frame_model) args =
  Action_args.decode ~action:"gift_rng"
    (read ~options ~fallback ~default_frame_model)
    args

let decode_non_shiny ?(options = Run_options.none) args =
  Action_args.decode ~action:"gift_rng" (species_and_dialog ~options) args

let apply_calibration (entry : R.Switch_rng_calibration.entry) p =
  {
    p with
    boot_offset_ms = p.boot_offset_ms + entry.boot_offset_ms;
    seed_shift = (p.seed_shift + entry.seed_shift) land W.seed_mask;
    ingame_offset =
      p.ingame_offset
      + R.Switch_rng_calibration.ingame_offset entry
          (Gift_dialog.press_sequence p.dialog);
  }

let target ?csf_offset p =
  let* delays, seeds =
    W.seed_column_of ~seeds:p.seeds ~seed_shift:p.seed_shift
  in
  let* model =
    Option.to_result
      ~none:("unknown frame_model " ^ p.frame_model)
      (W.find_frame_model p.frame_model)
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

let retarget (plan : plan) cal =
  target ~csf_offset:(C.csf_offset cal)
    {
      plan with
      boot_offset_ms = C.boot_offset_ms cal;
      ingame_offset = C.ingame_offset cal;
    }

(* A claim whose dialog fell out of step gives nothing (the YES/NO taken as
   NO): with no party, slot 1 is a miss to reset from, not a Summary to read.
   Otherwise check the Summary's star; a Switch miss goes to calibration. *)
let calibrated_shiny_at ~log ~label ~is_switch ?persistence (plan : plan) cal
    current_target slot =
  let { seeds; seed_shift; species; max_rare_candies; _ } = plan in
  let reading =
    if slot = 1 && not (Party_actions.has_party ~log) then None
    else
      Some
        (Wild_rng_steps.check_summary ~log ~species ~slot ~read_miss:is_switch)
  in
  match reading with
  | None ->
      log (label () ^ ": no Pokemon received (a press dropped); a miss.");
      false
  | Some `Shiny -> true
  | Some (`Not_shiny None) -> false
  | Some (`Not_shiny (Some (miss : Rng_miss_calibration.summary_miss))) ->
      let { R.Gift_target.seed; table_delay_ms = delay_ms; advance; _ } =
        !current_target
      in
      let target : Rng_miss_calibration.target =
        { seeds; seed_shift; seed; delay_ms; advance }
      in
      cal :=
        C.record ~log ~label:(label ()) ~species ~target ?persistence
          ~max_rare_candies ~slot !cal miss.observation;
      false

let live_game_steps ~log ?(reset_mode = Rng_reset.Mgba) ?persistence
    (plan : plan) initial_target =
  let { frame_model; boot_offset_ms; ingame_offset; dialog; prize_row; _ } =
    plan
  in
  let cal =
    ref (C.start ?persistence ~frame_model ~boot_offset_ms ~ingame_offset ())
  in
  let current_target = ref initial_target in
  let attempt = ref 0 and total = max 1 plan.attempts in
  let is_switch = frame_model = "switch" in
  let label () = Printf.sprintf "Gift RNG (attempt %d/%d)" !attempt total in
  let claim_prize () =
    incr attempt;
    match if !attempt = 1 then Ok !current_target else retarget plan !cal with
    | Error e ->
        log (label () ^ ": failed to recompute target: " ^ e);
        false
    | Ok tgt ->
        current_target := tgt;
        log (label () ^ ": " ^ R.Gift_target.describe tgt ^ ".");
        let cmds = dialog_presses ~dialog ~prize_row tgt.timings in
        Rng_reset.reset_and_submit ~log reset_mode cmds;
        M.mash Wire.B (Gift_dialog.mash_ms dialog);
        M.settle_back ~label:"gift rng prize" ~log;
        true
  in
  let persistence = if is_switch then persistence else None in
  let shiny_at =
    calibrated_shiny_at ~log ~label ~is_switch ?persistence plan cal
      current_target
  in
  { claim_prize; shiny_at; log; show_counters = Watch_report.counters }

let run game_steps ~attempts ~party =
  let report attempt phase =
    game_steps.show_counters
      (Wild_rng.watch_counters ~attempt ~total:attempts ~phase)
  in
  let rec loop n =
    if n > attempts then { end_ = Not_shiny; attempts = n - 1 }
    else (
      report n "reset";
      if not (game_steps.claim_prize ()) then
        { end_ = Claim_failed; attempts = n }
      else (
        report n "summary";
        if game_steps.shiny_at (party + 1) then (
          report n "shiny";
          { end_ = Shiny; attempts = n })
        else loop (n + 1)))
  in
  if party >= Capture.party_size then { end_ = Party_full; attempts = 0 }
  else loop 1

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
