(* Shared live RNG miss-distance reporting and Switch auto-calibration for
   Gift_rng and Wild_rng. *)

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
  | Wild of { slots : R.Wild_encounter.slot array; super_rod : bool }

type persistence = {
  path : string option;
  console_id : string;
  press_sequence : R.Switch_rng_calibration.press_sequence;
  saved_csf_offset : float option;
}

let saved_csf p = Option.bind p (fun p -> p.saved_csf_offset)

type delta = {
  boot_delta_ms : int;
  ingame_delta : int;
  seed_delta_frames : int;
}

type _ correction =
  | Damped : { previous_seed_delta : int option } -> delta correction
  | Rolling : {
      calibrator : R.Rolling_calibrator.t;
      used_boot_offset_ms : int;
      used_ingame_offset : int;
      used_csf_offset : float;
    }
      -> (R.Rolling_calibrator.t * R.Rolling_calibrator.estimate) correction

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

let persist_delta ~log ~label persistence ~boot_delta_ms ~ingame_delta =
  Option.iter
    (fun { path; console_id; press_sequence; _ } ->
      match
        R.Switch_rng_calibration.record_timing_miss ?path ~console_id
          press_sequence ~boot_delta_ms ~ingame_delta ()
      with
      | Ok _ -> ()
      | Error e -> log (Printf.sprintf "%s calibration warning: %s" label e))
    persistence

let persist_csf ~log ~label persistence csf =
  Option.iter
    (fun { path; console_id; press_sequence; _ } ->
      match
        R.Switch_rng_calibration.record_csf ?path ~console_id press_sequence csf
      with
      | Ok _ -> ()
      | Error e -> log (Printf.sprintf "%s calibration warning: %s" label e))
    persistence

let rolling ~calibrator ~used_boot_offset_ms ~used_ingame_offset
    ~used_csf_offset =
  Rolling
    { calibrator; used_boot_offset_ms; used_ingame_offset; used_csf_offset }

let apply_hit ~log ~label ~persistence ~previous_seed_delta (h : MS.hit) =
  let boot_delta_ms, ingame_delta =
    MS.damped_calibration_delta ~prev_seed_delta:previous_seed_delta h
  in
  log
    (Printf.sprintf
       "%s calibration: boot_offset_ms += %+d ms, ingame_offset += %+d adv."
       label boot_delta_ms ingame_delta);
  persist_delta ~log ~label persistence ~boot_delta_ms ~ingame_delta;
  { boot_delta_ms; ingame_delta; seed_delta_frames = h.seed_delta_frames }

let accept_rolling ~log ~label ~persistence ~used_boot_offset_ms
    ~used_ingame_offset ~used_csf_offset state
    (est : R.Rolling_calibrator.estimate) =
  let boot_delta_ms = est.boot_offset_ms - used_boot_offset_ms in
  let ingame_delta = est.ingame_offset - used_ingame_offset in
  log
    (Printf.sprintf
       "%s calibration (history=%d): boot_offset_ms=%d (changed by %+d ms), \
        ingame_offset=%d (changed by %+d adv), csf_offset=%.1f (changed by \
        %+.1f frames)."
       label est.sample_count est.boot_offset_ms boot_delta_ms est.ingame_offset
       ingame_delta est.csf_offset
       (est.csf_offset -. used_csf_offset));
  if boot_delta_ms <> 0 || ingame_delta <> 0 then
    persist_delta ~log ~label persistence ~boot_delta_ms ~ingame_delta;
  if est.csf_offset <> used_csf_offset then
    persist_csf ~log ~label persistence est.csf_offset;
  Some (state, est)

let reject_rolling ~log ~label ~calibrator ~seed_delta_frames ~advance_delta =
  let n = R.Rolling_calibrator.count calibrator in
  log
    (Printf.sprintf
       "%s calibration: ignored outlier (seed %+d frames, adv %+d); history=%d."
       label seed_delta_frames advance_delta n);
  None

let apply_rolling_hit ~log ~label ~persistence ~calibrator ~used_boot_offset_ms
    ~used_ingame_offset ~used_csf_offset (h : MS.hit) =
  match
    R.Rolling_calibrator.record calibrator ~used_boot_offset_ms
      ~used_ingame_offset ~used_csf_offset
      ~seed_delta_frames:h.seed_delta_frames ~advance_delta:h.advance_delta
  with
  | Rejected_outlier { seed_delta_frames; advance_delta } ->
      reject_rolling ~log ~label ~calibrator ~seed_delta_frames ~advance_delta
  | Accepted { state; estimate } ->
      accept_rolling ~log ~label ~persistence ~used_boot_offset_ms
        ~used_ingame_offset ~used_csf_offset state estimate

let search encounter ~species ~target
    (base_stats, delays, seeds, target_seed_index) obs =
  match encounter with
  | Method1 ->
      MS.search_method1 ~base_stats ~delays ~seeds ~target_seed_index
        ~target_advance:target.advance obs
  | Wild { slots; super_rod } ->
      MS.search_wild ~slots ~super_rod ~species ~base_stats ~delays ~seeds
        ~target_seed_index ~target_advance:target.advance obs

let correct : type a.
    log:(string -> unit) ->
    label:string ->
    persistence:persistence option ->
    a correction ->
    MS.hit ->
    a option =
 fun ~log ~label ~persistence correction hit ->
  match correction with
  | Damped { previous_seed_delta } ->
      Some (apply_hit ~log ~label ~persistence ~previous_seed_delta hit)
  | Rolling
      { calibrator; used_boot_offset_ms; used_ingame_offset; used_csf_offset }
    ->
      apply_rolling_hit ~log ~label ~persistence ~calibrator
        ~used_boot_offset_ms ~used_ingame_offset ~used_csf_offset hit

let log_observation ~log ~label ~species encounter obs =
  let description = MS.format_observation obs in
  let observed =
    match encounter with
    | Method1 -> description
    | Wild _ -> species ^ " (" ^ description ^ ")"
  in
  log (Printf.sprintf "%s: observed %s." label observed)

let report_and_calibrate ~log ~label ~species ~encounter ~target ?persistence
    correction obs =
  log_observation ~log ~label ~species encounter obs;
  match load_search_inputs ~species target with
  | Error e ->
      log (Printf.sprintf "%s miss search skipped: %s" label e);
      None
  | Ok inputs ->
      let hits = search encounter ~species ~target inputs obs in
      log
        (MS.format_miss_report ~target_seed:target.seed
           ~target_delay_ms:target.delay_ms ~target_advance:target.advance hits);
      let closest = List.nth_opt hits 0 in
      Option.bind closest (correct ~log ~label ~persistence correction)
