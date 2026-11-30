module J = Json_field
module M = Menu_input
module R = Frlg_rng
module T = Frlg_rng.Rng_timings

type plan = {
  species : string;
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
}

type game_steps = {
  claim_prize : unit -> bool;
  shiny_at : int -> bool;
  log : string -> unit;
  show_counters : Wire.Watch.counter list -> unit;
}

type end_ = Shiny | Not_shiny | Claim_failed | Party_full
type outcome = { end_ : end_; attempts : int }

(* Port of collect_gamecorner_after_delay in PokemonFRLG_BlindNavigation.cpp:
   2 dialog presses (200/1300 ms), padded 5-slot navigation (100/300 ms per
   Down, 400 ms wait for remaining slots), select + wait, confirm (200/2800 ms),
   and 2000 ms B mash to decline the nickname. *)
let dialog_cooldown_ms = 1300
let prize_tap_hold_ms = 200
let nav_hold_ms = 100
let nav_release_ms = 300
let nav_slot_ms = 400
let prize_confirm_release_ms = 2800
let nickname_mash_ms = 2000

(* GamePilot's own: the fork talks to the clerk right after the recap's B.
   A save with a long "Previously on your quest" recap (several scenes) is
   still on it then and eats the talk's A (console B, 22-switch-dratini,
   2026-11-30), so the talk waits this long first, taken from the wait before
   the claim's A: that A lands on the same frame. *)
let recap_lead_ms = 5000

(* The lead leaves this much of the wait between selecting the prize and the
   claim's A: "So, you want the DRATINI?" prints and its YES/NO shows in about
   a second. Taking the whole of a short wait put the claim's A 200 ms after
   the select, on the printing text, where it was lost; the nickname's B then
   answered NO (console B, 22-switch-dratini, 2026-11-30, run 4). *)
let confirm_gap_ms = 2000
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
  let* sid = W.resolved_id ~where ~options ~fallback:fallback.sid "sid" args in
  let* tid = W.resolved_id ~where ~options ~fallback:fallback.tid "tid" args in
  let* prize_row = prize_row ~where args in
  let+ species = J.string ~where "species" args in
  {
    species;
    prize_row;
    tid;
    sid;
    seeds = Option.value ~default:(W.default_seeds_for_model model) seeds;
    boot_offset_ms = 0;
    seed_shift;
    ingame_offset;
    frame_model = model;
    min_advance;
    max_advance;
    attempts;
  }

let decode ?(options = Run_options.none)
    ?(fallback = Wild_rng_plan.no_trainer_ids)
    ?(default_frame_model = Wild_rng_plan.default_frame_model) args =
  Action_args.decode ~action:"gift_rng"
    (read ~options ~fallback ~default_frame_model)
    args

let apply_calibration (entry : R.Switch_rng_calibration.entry) p =
  {
    p with
    boot_offset_ms = p.boot_offset_ms + entry.boot_offset_ms;
    seed_shift = (p.seed_shift + entry.seed_shift) land Wild_rng_plan.seed_mask;
    ingame_offset =
      p.ingame_offset + R.Switch_rng_calibration.ingame_offset entry Gift;
  }

let apply_timing_delta ~boot_delta_ms ~ingame_delta p =
  {
    p with
    boot_offset_ms = p.boot_offset_ms + boot_delta_ms;
    ingame_offset = p.ingame_offset + ingame_delta;
  }

let target p =
  let* delays, seeds =
    Wild_rng_plan.seed_column_of ~seeds:p.seeds ~seed_shift:p.seed_shift
  in
  let* model =
    Option.to_result
      ~none:("unknown frame_model " ^ p.frame_model)
      (Wild_rng_plan.find_frame_model p.frame_model)
  in
  let model, calibrations =
    Wild_rng_plan.calibrated_model ~boot_offset_ms:p.boot_offset_ms
      ~ingame_offset:p.ingame_offset model
  in
  let none =
    Printf.sprintf "no shiny gift %s in %s at advances %d..%d" p.species p.seeds
      p.min_advance p.max_advance
  in
  Option.to_result ~none
    (R.Gift_target.find ~calibrations model ~delays ~seeds
       ~tid_xor_sid:(p.tid lxor p.sid) ~min_advance:p.min_advance
       ~max_advance:p.max_advance)

let prize_presses ~prize_row (t : T.t) =
  let down = M.hold ~hold_ms:nav_hold_ms ~cooldown_ms:nav_release_ms in
  let downs = List.init prize_row (fun _ -> down Wire.Down) in
  let pad_slots = max 0 (Game_corner.prize_slots - prize_row) in
  let pads =
    List.init pad_slots (fun _ -> Wire.Wait { wait_ms = nav_slot_ms })
  in
  let wait_ms = max 0 (t.ingame_delay_ms - T.gift_fixed_duration_ms) in
  let lead_ms = min recap_lead_ms (max 0 (wait_ms - confirm_gap_ms)) in
  let wait_ms = wait_ms - lead_ms in
  [
    Wire.Wait { wait_ms = lead_ms };
    M.hold ~hold_ms:prize_tap_hold_ms ~cooldown_ms:dialog_cooldown_ms Wire.A;
    M.hold ~hold_ms:prize_tap_hold_ms ~cooldown_ms:dialog_cooldown_ms Wire.A;
  ]
  @ downs @ pads
  @ [
      M.hold ~hold_ms:prize_tap_hold_ms ~cooldown_ms:wait_ms Wire.A;
      M.hold ~hold_ms:prize_tap_hold_ms ~cooldown_ms:prize_confirm_release_ms
        Wire.A;
    ]

let blind_presses ~prize_row t =
  Wild_rng_steps.title_presses t @ prize_presses ~prize_row t

let execute_claim ~log ~reset_mode ~prize_row timings =
  Rng_reset.reset_and_submit ~log reset_mode (blind_presses ~prize_row timings);
  M.mash Wire.B nickname_mash_ms;
  M.settle_back ~label:"gift rng prize" ~log;
  true

let attempt_label ~attempt ~total =
  Printf.sprintf "Gift RNG (attempt %d/%d)" !attempt total

let next_gift_target ~attempt ~current_plan ~current_target =
  incr attempt;
  if !attempt = 1 then Ok !current_target else target !current_plan

let calibrate_miss ~log ~label ~is_switch ?persistence ~current_plan
    ~prev_seed_delta ~(tgt : R.Gift_target.t) obs =
  let p = !current_plan in
  let target : Rng_miss_calibration.target =
    {
      seeds = p.seeds;
      seed_shift = p.seed_shift;
      seed = tgt.seed;
      delay_ms = tgt.table_delay_ms;
      advance = tgt.advance;
    }
  in
  let persistence = if is_switch then persistence else None in
  match
    Rng_miss_calibration.report_and_calibrate ~log ~label ~species:p.species
      ~encounter:Method1 ~target ?persistence
      (Damped { previous_seed_delta = !prev_seed_delta })
      obs
  with
  | None -> ()
  | Some d ->
      prev_seed_delta := Some d.seed_delta_frames;
      current_plan :=
        apply_timing_delta ~boot_delta_ms:d.boot_delta_ms
          ~ingame_delta:d.ingame_delta p

let live_game_steps ~log ?(reset_mode = Rng_reset.Mgba) ?persistence
    (initial_plan : plan) initial_target =
  let current_plan = ref initial_plan in
  let current_target = ref initial_target in
  let prev_seed_delta = ref None in
  let attempt = ref 0 and total = max 1 initial_plan.attempts in
  let is_switch = initial_plan.frame_model = "switch" in
  let label () = attempt_label ~attempt ~total in
  let claim_prize () =
    match next_gift_target ~attempt ~current_plan ~current_target with
    | Error e ->
        log (label () ^ ": failed to recompute target: " ^ e);
        false
    | Ok tgt ->
        current_target := tgt;
        log (label () ^ ": " ^ R.Gift_target.describe tgt ^ ".");
        execute_claim ~log ~reset_mode ~prize_row:!current_plan.prize_row
          tgt.timings
  in
  let shiny_at slot =
    match Wild_rng_steps.check_summary ~log ~slot ~read_miss:is_switch with
    | `Shiny -> true
    | `Not_shiny None -> false
    | `Not_shiny (Some miss) ->
        calibrate_miss ~log ~label:(label ()) ~is_switch ?persistence
          ~current_plan ~prev_seed_delta ~tgt:!current_target miss.observation;
        false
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
