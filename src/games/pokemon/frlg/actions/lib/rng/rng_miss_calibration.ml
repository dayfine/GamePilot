(* Live RNG miss reporting and Switch auto-calibration, static/gift/wild. *)

module R = Frlg_rng
module MS = Frlg_rng.Rng_miss_search

type summary_miss = { species : string option; observation : MS.observation }

let skills_page = 2

let miss_gender_of = function
  | Some Frlg_text.Summary_stats.Male -> MS.Male
  | Some Female -> Female
  | Some Genderless -> Genderless
  | None -> Unknown

let miss_stats_of (s : Frlg_text.Summary_stats.stats) : MS.stats =
  { hp = s.hp; atk = s.atk; def = s.def; spa = s.spa; spd = s.spd; spe = s.spe }

let read_page2_stats glyphs =
  Summary_paging.to_page skills_page;
  Summary_paging.settled (fun () -> Frlg_text.Summary_stats.read_stats glyphs)
  |> Option.map miss_stats_of

let read_summary_miss () =
  let glyphs = Text_data.glyphs () in
  let level =
    Summary_paging.settled (fun () -> Frlg_text.Summary_stats.read_level glyphs)
  in
  Option.map
    (fun level ->
      let species = Summary_paging.settled Party_species.read_shown in
      let nature = Frlg_text.Summary_stats.read_nature glyphs in
      let gender = miss_gender_of (Frlg_text.Summary_stats.read_gender ()) in
      let stats = read_page2_stats glyphs in
      { species; observation = { MS.nature; gender; level; stats } })
    level

type target = {
  seeds : string;
  seed_shift : int;
  seed : int;
  delay_ms : int;
  advance : int;
}

type encounter =
  | Method1
  | Roamer
  | Wild of { slots : R.Wild_encounter.slot array; super_rod : bool }

type persistence = {
  path : string option;
  console_id : string;
  press_sequence : R.Switch_rng_calibration.press_sequence;
  saved_entry : R.Switch_rng_calibration.entry option;
  now_s : float;
}

let saved_csf p =
  Option.bind p (fun p ->
      Option.bind p.saved_entry (fun e ->
          R.Switch_rng_calibration.csf_offset e p.press_sequence))

(* The saved misses as this run's window: the run's offsets are the plan's base
   ones plus the saved entry's, and the history is in the entry's terms. *)
let carried_calibrator persistence ~used_boot_offset_ms ~used_ingame_offset =
  let module C = R.Switch_rng_calibration in
  match persistence with
  | Some { saved_entry = Some e; press_sequence; now_s; _ } ->
      C.miss_history ~now_s e press_sequence
      |> R.Rng_miss_history.window
           ~boot_base_ms:(used_boot_offset_ms - e.boot_offset_ms)
           ~ingame_base:(used_ingame_offset - C.ingame_offset e press_sequence)
      |> R.Rolling_calibrator.carry R.Rolling_calibrator.empty
  | _ -> R.Rolling_calibrator.empty

type correction = {
  calibrator : R.Rolling_calibrator.t;
  used_boot_offset_ms : int;
  used_ingame_offset : int;
  used_csf_offset : float;
}

let ( let* ) = Result.bind

let load_search_inputs ~species target =
  let* db = R.Base_stats.load () in
  let* base_stats =
    Option.to_result
      ~none:("base stats not found for species " ^ species)
      (R.Base_stats.find db species)
  in
  let* delays, seed_col =
    Wild_rng_plan.seed_column_of ~seeds:target.seeds
      ~seed_shift:target.seed_shift
  in
  let* target_seed_index =
    Option.to_result
      ~none:
        (Printf.sprintf "target seed %04X not in %s" target.seed target.seeds)
      (MS.find_seed_index ~delays ~seeds:seed_col ~seed:target.seed
         ~table_delay_ms:target.delay_ms)
  in
  Ok (base_stats, delays, seed_col, target_seed_index)

let warn ~log ~label = function
  | Ok _ -> ()
  | Error e -> log (Printf.sprintf "%s calibration warning: %s" label e)

(* Each committed miss joins the console's history; the offsets move once, by
   the last estimate, from the base the attempts' calibration started from. *)
let persist_miss ~log ~label p ~boot_delta_ms ~ingame_delta miss =
  R.Switch_rng_calibration.record_timing_miss ?path:p.path
    ~console_id:p.console_id ~miss ~now_s:p.now_s p.press_sequence
    ~boot_delta_ms ~ingame_delta ()
  |> warn ~log ~label

let persist_misses ~log ~label persistence ~misses ~boot_delta_ms ~ingame_delta
    =
  let earlier, last =
    match List.rev misses with
    | [] -> ([], None)
    | last :: rev_earlier -> (List.rev rev_earlier, Some last)
  in
  Option.iter
    (fun p ->
      List.iter
        (persist_miss ~log ~label p ~boot_delta_ms:0 ~ingame_delta:0)
        earlier;
      Option.iter (persist_miss ~log ~label p ~boot_delta_ms ~ingame_delta) last)
    persistence

let persist_csf ~log ~label persistence csf =
  Option.iter
    (fun { path; console_id; press_sequence; _ } ->
      R.Switch_rng_calibration.record_csf ?path ~console_id press_sequence csf
      |> warn ~log ~label)
    persistence

let rolling ~calibrator ~used_boot_offset_ms ~used_ingame_offset
    ~used_csf_offset =
  { calibrator; used_boot_offset_ms; used_ingame_offset; used_csf_offset }

(* The fork's apply_seed_bump, in ms: one frame moves the seed one row. *)
let attempt_boot_offset_ms calibrator boot_offset_ms =
  let frames =
    R.Rng_uncertain_history.seed_bump_frames
      (R.Rolling_calibrator.uncertain calibrator)
  in
  boot_offset_ms
  + int_of_float
      (Float.round
         (float_of_int frames *. R.Rolling_calibrator.default_frame_duration_ms))

(* An accepted miss (the window's newest sample) as the history keeps it: its
   shifts from the base offsets the console's calibration holds. *)
let history_miss (c : correction) state (est : R.Rolling_calibrator.estimate) =
  let of_sample (s : R.Rolling_calibrator.sample) =
    {
      R.Rng_miss_history.boot_shift_ms =
        s.implied_boot_offset_ms -. float_of_int c.used_boot_offset_ms;
      ingame_shift = s.implied_ingame_offset - c.used_ingame_offset;
      window_size = est.sample_count;
    }
  in
  List.nth_opt (R.Rolling_calibrator.samples state) 0 |> Option.map of_sample

let log_estimate ~log ~label (c : correction)
    (est : R.Rolling_calibrator.estimate) =
  log
    (Printf.sprintf
       "%s calibration (history=%d): boot_offset_ms=%d (changed by %+d ms), \
        ingame_offset=%d (changed by %+d adv), csf_offset=%.1f (changed by \
        %+.1f frames)."
       label est.sample_count est.boot_offset_ms
       (est.boot_offset_ms - c.used_boot_offset_ms)
       est.ingame_offset
       (est.ingame_offset - c.used_ingame_offset)
       est.csf_offset
       (est.csf_offset -. c.used_csf_offset))

let log_outlier ~log ~label calibrator ~seed_delta_frames ~advance_delta =
  log
    (Printf.sprintf
       "%s calibration: ignored outlier (seed %+d frames, adv %+d); history=%d."
       label seed_delta_frames advance_delta
       (R.Rolling_calibrator.count calibrator))

(* One committed hit into the window, with the offsets its attempt used. *)
let record_hit ~log ~label c (cal, est, misses)
    ((u : R.Rng_uncertain_history.used), (h : MS.hit)) =
  match
    R.Rolling_calibrator.record cal ~used_boot_offset_ms:u.boot_offset_ms
      ~used_ingame_offset:u.ingame_offset ~used_csf_offset:u.csf_offset
      ~seed_delta_frames:h.seed_delta_frames ~advance_delta:h.advance_delta
  with
  | Rejected_outlier { seed_delta_frames; advance_delta } ->
      log_outlier ~log ~label cal ~seed_delta_frames ~advance_delta;
      (cal, est, misses)
  | Accepted { state; estimate } ->
      let miss = history_miss c state estimate in
      (state, Some estimate, Option.to_list miss @ misses)

let describe_hit (_, (h : MS.hit)) = Printf.sprintf "%04X / %d" h.seed h.advance

let log_committed ~log ~label committed =
  let hits = String.concat ", " (List.map describe_hit committed) in
  log
    (Printf.sprintf "%s: hits from previous %d attempt(s): %s." label
       (List.length committed) hits)

let commit ~log ~label ~persistence (c : correction) committed =
  log_committed ~log ~label committed;
  let start =
    R.Rolling_calibrator.with_uncertain c.calibrator
      R.Rng_uncertain_history.empty
  in
  let cal, est, misses =
    List.fold_left (record_hit ~log ~label c) (start, None, []) committed
  in
  Option.iter
    (fun (est : R.Rolling_calibrator.estimate) ->
      log_estimate ~log ~label c est;
      persist_misses ~log ~label persistence ~misses:(List.rev misses)
        ~boot_delta_ms:(est.boot_offset_ms - c.used_boot_offset_ms)
        ~ingame_delta:(est.ingame_offset - c.used_ingame_offset);
      if est.csf_offset <> c.used_csf_offset then
        persist_csf ~log ~label persistence est.csf_offset)
    est;
  (cal, est)

let attempt_used (c : correction) : R.Rng_uncertain_history.used =
  {
    boot_offset_ms = attempt_boot_offset_ms c.calibrator c.used_boot_offset_ms;
    ingame_offset = c.used_ingame_offset;
    csf_offset = c.used_csf_offset;
  }

let keep_uncertain ~log ~label (c : correction) uncertain =
  log
    (Printf.sprintf
       "%s: more than 1 possible advances value hit; %d uncertain attempt(s) \
        kept."
       label
       (R.Rng_uncertain_history.length uncertain));
  (R.Rolling_calibrator.with_uncertain c.calibrator uncertain, None)

(* The fork's update_history, forced to finish (no Rare Candy refinement). *)
let decide ~log ~label ~persistence (c : correction) hits =
  let uncertain = R.Rolling_calibrator.uncertain c.calibrator in
  match
    R.Rng_uncertain_history.update ~force_finish:true uncertain (attempt_used c)
      hits
  with
  | No_hits | Undetermined -> (c.calibrator, None)
  | Tie uncertain -> keep_uncertain ~log ~label c uncertain
  | Commit committed -> commit ~log ~label ~persistence c committed

let search encounter ~species ~target ~advances_radius
    (base_stats, delays, seeds, target_seed_index) obs =
  let target_advance = target.advance in
  match encounter with
  | Method1 ->
      MS.search_method1 ~base_stats ~delays ~seeds ~target_seed_index
        ~target_advance ~advances_radius obs
  | Roamer ->
      (* The fork's RoamingLegendaryRng reads the level as 50, the roamer's. *)
      MS.search_method1 ~roaming:true ~base_stats ~delays ~seeds
        ~target_seed_index ~target_advance ~advances_radius
        { obs with level = R.Pokemon_generation.roamer_level }
  | Wild { slots; super_rod } ->
      MS.search_wild ~slots ~super_rod ~species ~base_stats ~delays ~seeds
        ~target_seed_index ~target_advance ~advances_radius obs

let log_observation ~log ~label ~species encounter obs =
  let description = MS.format_observation obs in
  let observed =
    match encounter with
    | Method1 | Roamer -> description
    | Wild _ -> species ^ " (" ^ description ^ ")"
  in
  log (Printf.sprintf "%s: observed %s." label observed)

let report_and_calibrate ~log ~label ~species ~encounter ~target ?persistence
    correction obs =
  log_observation ~log ~label ~species encounter obs;
  match load_search_inputs ~species target with
  | Error e ->
      log (Printf.sprintf "%s miss search skipped: %s" label e);
      (correction.calibrator, None)
  | Ok inputs ->
      let advances_radius = R.Rolling_calibrator.advances_radius in
      let advances_radius = advances_radius correction.calibrator in
      let hits =
        search encounter ~species ~target ~advances_radius inputs obs
      in
      log
        (MS.format_miss_report ~target_seed:target.seed
           ~target_delay_ms:target.delay_ms ~target_advance:target.advance hits);
      decide ~log ~label ~persistence correction hits
