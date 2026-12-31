(* Live RNG miss reporting and Switch auto-calibration, static/gift/wild;
   misses are decided by the fork's update_history rule
   (Rolling_calibrator.record) and their committed states feed the offset
   scores (Rng_offset_scores), GamePilot's own. *)

module R = Frlg_rng
module MS = R.Rng_miss_search
module Cal = R.Switch_rng_calibration
module RC = R.Rolling_calibrator
module SS = Frlg_text.Summary_stats
module Searcher = Rng_miss_searcher

type summary_miss = { species : string option; observation : MS.observation }

let skills_page = 2

(* Un-nicknamed Nidoran♂/♀ embed their gender symbol in the species name and
   leave Summary Page 1's separate gender icon blank. *)
let gender_of_summary ~species = function
  | Some SS.Male -> MS.Male
  | Some Female -> Female
  | Some Genderless when species = Some "nidoran-m" -> Male
  | Some Genderless when species = Some "nidoran-f" -> Female
  | Some Genderless -> Genderless
  | None -> Unknown

let miss_stats_of (s : SS.stats) : MS.stats =
  { hp = s.hp; atk = s.atk; def = s.def; spa = s.spa; spd = s.spd; spe = s.spe }

let read_summary_miss () =
  let glyphs = Text_data.glyphs () in
  let settled read = Summary_paging.settled (fun () -> read glyphs) in
  match settled SS.read_level with
  | None -> None
  | Some level ->
      let species = Summary_paging.settled Party_species.read_shown in
      let nature = settled SS.read_nature in
      let gender = gender_of_summary ~species (SS.read_gender ()) in
      Summary_paging.to_page skills_page;
      let stats = Option.map miss_stats_of (settled SS.read_stats) in
      Some { species; observation = { MS.nature; gender; level; stats } }

type target = Searcher.target = {
  seeds : string;
  seed_shift : int;
  seed : int;
  delay_ms : int;
  advance : int;
}

type encounter = Searcher.encounter =
  | Method1
  | Roamer
  | Wild of { slots : R.Wild_encounter.slot array; super_rod : bool }

type persistence = {
  path : string option;
  console_id : string;
  press_sequence : Cal.press_sequence;
  location : string option;
  saved_entry : Cal.entry option;
  now_s : float;
}

let persistence ?path ?location ?saved_entry ~console_id ~press_sequence ~now_s
    () =
  { path; console_id; press_sequence; location; saved_entry; now_s }

let saved_csf = function
  | Some ({ saved_entry = Some e; location; _ } as p) ->
      Cal.csf_offset ?location e p.press_sequence
  | _ -> None

(* The saved misses as this run's window: the run's offsets are the plan's base
   ones plus the saved entry's, and the history is in the entry's terms. *)
let carried_calibrator persistence ~used_boot_offset_ms ~used_ingame_offset =
  match persistence with
  | Some { saved_entry = Some e; press_sequence; location; now_s; _ } ->
      let saved_ingame = Cal.ingame_offset ?location e press_sequence in
      Cal.miss_history ?location ~now_s e press_sequence
      |> R.Rng_miss_history.window
           ~boot_base_ms:(used_boot_offset_ms - e.boot_offset_ms)
           ~ingame_base:(used_ingame_offset - saved_ingame)
      |> RC.carry RC.empty ~origin_boot_offset_ms:used_boot_offset_ms
           ~origin_ingame_offset:used_ingame_offset
  | _ -> RC.empty

let saved_exclusions = function
  | Some ({ saved_entry = Some e; location = Some location; _ } as p) ->
      Cal.excluded_targets ~now_s:p.now_s e p.press_sequence ~location
  | _ -> []

type correction = {
  calibrator : RC.t;
  used_boot_offset_ms : int;
  used_ingame_offset : int;
  used_csf_offset : float;
}

let warn ~log ~label = function
  | Ok _ -> ()
  | Error e -> log (Printf.sprintf "%s calibration warning: %s" label e)

let persist_exclusion ~log ~label persistence target =
  match persistence with
  | Some ({ location = Some location; _ } as p) ->
      Cal.record_excluded_target ?path:p.path ~console_id:p.console_id
        ~now_s:p.now_s p.press_sequence ~location target
      |> warn ~log ~label
  | _ -> ()

let rolling ~calibrator ~used_boot_offset_ms ~used_ingame_offset
    ~used_csf_offset =
  { calibrator; used_boot_offset_ms; used_ingame_offset; used_csf_offset }

(* This run's misses a decision committed, oldest first, as the history keeps
   them: their shifts from the offsets the attempt used. The saved ones it
   committed too are older in the window, and stay in the history as they are. *)
let history_misses (c : correction) state (est : RC.estimate) ~attempts =
  let waiting = RC.saved_waiting in
  let own = attempts - (waiting c.calibrator - waiting state) in
  let boot_shift ms = ms -. float_of_int c.used_boot_offset_ms in
  let of_sample (s : RC.sample) =
    {
      R.Rng_miss_history.boot_shift_ms = boot_shift s.implied_boot_offset_ms;
      ingame_shift = s.implied_ingame_offset - c.used_ingame_offset;
      candidate_shifts =
        List.map
          (fun (b, i) -> (boot_shift b, i - c.used_ingame_offset))
          s.candidates;
      window_size = est.sample_count + waiting state;
    }
  in
  RC.samples state
  |> List.filteri (fun i _ -> i < own)
  |> List.rev_map of_sample

let log_estimate ~log ~label (c : correction) state (est : RC.estimate) =
  let module S = R.Rng_offset_scores in
  let scores = RC.scores state in
  let best = S.best scores in
  log
    (Printf.sprintf
       "%s calibration (%d miss(es), best %+d frames / %+d adv from the start, \
        score %.2f): boot_offset_ms=%d (changed by %+d ms), ingame_offset=%d \
        (changed by %+d adv), csf_offset=%.1f (changed by %+.1f frames)."
       label
       (List.length (S.misses scores))
       best.frames best.advances (S.score scores best) est.boot_offset_ms
       (est.boot_offset_ms - c.used_boot_offset_ms)
       est.ingame_offset
       (est.ingame_offset - c.used_ingame_offset)
       est.csf_offset
       (est.csf_offset -. c.used_csf_offset))

(* Each committed miss joins the history; the last one carries the offsets'
   change. *)
let persist_to ~log ~label p (c : correction) state (est : RC.estimate)
    ~attempts =
  let misses = history_misses c state est ~attempts in
  let last = List.length misses - 1 in
  let boot_d = est.boot_offset_ms - c.used_boot_offset_ms in
  let ingame_d = est.ingame_offset - c.used_ingame_offset in
  let save i miss =
    let boot_delta_ms = if i = last then boot_d else 0 in
    let ingame_delta = if i = last then ingame_d else 0 in
    Cal.record_timing_miss ?path:p.path ~console_id:p.console_id ~miss
      ?location:p.location ~now_s:p.now_s p.press_sequence ~boot_delta_ms
      ~ingame_delta ()
    |> warn ~log ~label
  in
  List.iteri save misses;
  if est.csf_offset <> c.used_csf_offset then
    Cal.record_csf ?path:p.path ~console_id:p.console_id ?location:p.location
      p.press_sequence est.csf_offset
    |> warn ~log ~label

(* The advance the hits landed on, aimed at [advance - advance_delta]; [None]
   when they disagree on its parity, as a landing record needs one. *)
let landing = function
  | [] -> None
  | (h : MS.hit) :: rest ->
      let parity (x : MS.hit) = R.Landing_parity.of_advance x.advance in
      if List.for_all (fun x -> parity x = parity h) rest then
        Some (h.advance - h.advance_delta, h.advance)
      else None

let persist_landing ~log ~label persistence hits =
  match (persistence, landing hits) with
  | Some p, Some (aimed, landed) ->
      Cal.record_landing ?path:p.path ~console_id:p.console_id
        ?location:p.location p.press_sequence ~aimed ~landed
      |> warn ~log ~label
  | _ -> ()

(* The console's saved file, not the run's start: a miss this run may have
   locked or freed the parity. *)
let locked_parity = function
  | None -> None
  | Some p ->
      let load = Cal.load_console ?path:p.path ~console_id:p.console_id () in
      let entry = Result.value load ~default:p.saved_entry in
      let parity e =
        Cal.locked_parity ?location:p.location e p.press_sequence
      in
      Option.bind entry parity

let commit ~log ~label ~persistence (c : correction) hits state est ~attempts =
  if List.length hits > 1 && R.Rng_miss_refine.one_pokemon hits then
    log
      (label
     ^ ": one Pokémon at several advances: the seed is timed, the advance once \
        misses agree.");
  if attempts > 1 then
    log
      (Printf.sprintf "%s: hits from the previous %d attempt(s) decided." label
         attempts);
  persist_landing ~log ~label persistence hits;
  log_estimate ~log ~label c state est;
  Option.iter
    (fun p -> persist_to ~log ~label p c state est ~attempts)
    persistence;
  (state, Some est)

(* The fork's update_history (Rolling_calibrator.record): a miss of several
   in-game offsets moves the aim only when one repeats across attempts; its
   committed states join the offset scores and the next offsets are their best.
   One Pokémon at several advances corrects the seed's offset, and the advance's
   once the misses agree on it.
   The landing joins the console's parity record (GamePilot's own, see
   Landing_parity). *)
let record ~log ~label ~persistence (c : correction) hits =
  let deltas (h : MS.hit) = (h.seed_delta_frames, h.advance_delta) in
  match
    RC.record c.calibrator ~used_boot_offset_ms:c.used_boot_offset_ms
      ~used_ingame_offset:c.used_ingame_offset
      ~used_csf_offset:c.used_csf_offset
      ~one_pokemon:(R.Rng_miss_refine.one_pokemon hits)
      ~hits:(List.map deltas hits)
  with
  | Nothing_matched -> (c.calibrator, None)
  | Tied state ->
      (* A tie: the miss waits as uncertain, the offsets stay. *)
      let n = RC.uncertain_count state in
      let msg =
        Printf.sprintf
          "%s: More than 1 possible advances value hit (%d uncertain \
           attempt(s)); offsets unchanged."
          label n
      in
      log msg;
      (state, None)
  | Updated { state; estimate; attempts } ->
      commit ~log ~label ~persistence c hits state estimate ~attempts

type decision = Undetermined | Decided of (RC.t * RC.estimate option)

(* The fork's MAX_ADVANCE_POSSIBILITIES: more states than this, not all one,
   ask for a Rare Candy first. *)
let max_advance_possibilities = 1

let decide ~log ~label ?persistence ~force_finish (c : correction) hits =
  if
    (not force_finish)
    && List.length hits > max_advance_possibilities
    && not (R.Rng_miss_refine.all_equal hits)
  then Undetermined
  else Decided (record ~log ~label ~persistence c hits)

let search_miss ~log ~label ~species ~encounter ~target ~advances_radius obs =
  log
    (Printf.sprintf "%s: observed %s." label
       (Searcher.describe_observation ~species encounter obs));
  match Searcher.load ~species ~encounter target with
  | Error e ->
      log (Printf.sprintf "%s miss search skipped: %s" label e);
      None
  | Ok s ->
      let obs = Searcher.observed s ~levels_gained:0 obs in
      let hits = Searcher.search s ~advances_radius obs in
      log (Searcher.report s hits);
      Some (s, obs, hits)

let report_and_calibrate ~log ~label ~species ~encounter ~target ?persistence
    correction obs =
  match
    search_miss ~log ~label ~species ~encounter ~target
      ~advances_radius:RC.advances_radius obs
  with
  | None -> (correction.calibrator, None)
  | Some (_, _, hits) -> record ~log ~label ~persistence correction hits
