(* Port of the 10-attempt rolling calibration history from
   PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngCalibration.cpp. *)

type sample = { implied_boot_offset_ms : float; implied_ingame_offset : int }

type advance_obs = {
  used_ingame_offset : int;
  seed_delta_frames : int;
  advance_delta : int;
}

type estimate = {
  boot_offset_ms : int;
  ingame_offset : int;
  csf_offset : float;
  sample_count : int;
}

type t = {
  max_history : int;
  frame_duration_ms : float;
  max_seed_delta : int;
  max_advance_delta : int;
  samples : sample list;
  advance_obs : advance_obs list;
  run_samples : int;
  uncertain : Rng_uncertain_history.t;
}

type outcome =
  | Accepted of { state : t; estimate : estimate }
  | Rejected_outlier of { seed_delta_frames : int; advance_delta : int }

let max_history_length = 10
let max_seed_delta_frames = 30
let max_advance_delta = 50
let min_parity_lock_samples = 3
let default_frame_duration_ms = Rng_timings.switch.frame_duration_ms

let create ?(max_history = max_history_length)
    ?(frame_duration_ms = default_frame_duration_ms)
    ?(max_seed_delta = max_seed_delta_frames)
    ?(max_advance_delta = max_advance_delta) () =
  {
    max_history = max 1 max_history;
    frame_duration_ms;
    max_seed_delta = max 0 max_seed_delta;
    max_advance_delta = max 0 max_advance_delta;
    samples = [];
    advance_obs = [];
    run_samples = 0;
    uncertain = Rng_uncertain_history.empty;
  }

let empty = create ()
let count t = List.length t.samples
let initial_advances_radius = 1024
let min_advances_radius = 4

(* get_advances_radius: halved once per miss in the window, at least 4. *)
let advances_radius t =
  let rec halve radius n =
    if n = 0 then radius
    else
      let half = radius / 2 in
      if half <= min_advances_radius then min_advances_radius
      else halve half (n - 1)
  in
  halve initial_advances_radius (count t)

let samples t = t.samples
let uncertain t = t.uncertain
let with_uncertain t uncertain = { t with uncertain }

let reset t =
  {
    t with
    samples = [];
    advance_obs = [];
    run_samples = 0;
    uncertain = Rng_uncertain_history.empty;
  }

let rec take n = function
  | [] -> []
  | _ when n <= 0 -> []
  | x :: xs -> x :: take (n - 1) xs

(* Only the window is carried: the advance observations behind parity_locked
   belong to one target. A carried window never rejects an outlier
   (window_for): the console or the plan may have changed since. *)
let carry t samples = { (reset t) with samples = take t.max_history samples }
let opt_max acc v = Some (Option.fold ~none:v ~some:(max v) acc)
let opt_min acc v = Some (Option.fold ~none:v ~some:(min v) acc)

let step_bounds (max_neg, min_pos) o =
  if o.advance_delta = -1 then (opt_max max_neg o.used_ingame_offset, min_pos)
  else (max_neg, opt_min min_pos o.used_ingame_offset)

let bracket_bounds obs = List.fold_left step_bounds (None, None) obs
let hit_target_advance o = o.seed_delta_frames = 0 && o.advance_delta = 0

(* Locked: no hit on the target seed and advance (an off-seed hit does not
   count), recent misses all by one, and every -1 miss used an offset no greater
   than every +1 miss's (adjacent offsets bracketing, or one offset straddling). *)
let parity_locked t =
  let recent = take min_parity_lock_samples t.advance_obs in
  List.length recent = min_parity_lock_samples
  && (not (List.exists hit_target_advance t.advance_obs))
  && List.for_all (fun o -> abs o.advance_delta = 1) recent
  &&
  match bracket_bounds recent with
  | Some max_neg, Some min_pos -> max_neg <= min_pos
  | _ -> false

let sum_samples samples =
  List.fold_left
    (fun (boot_acc, ingame_acc, n) s ->
      ( boot_acc +. s.implied_boot_offset_ms,
        ingame_acc + s.implied_ingame_offset,
        n + 1 ))
    (0.0, 0, 0) samples

let round_int x = int_of_float (Float.round x)

(* The fork's calibration: a hit on the advance keeps the calibration; a miss by one
   advance bumps the CSF half a frame toward it (mod 2 frames) to flip the
   parity, the in-game total still the mean; any other miss keeps the CSF. *)
let csf_half_frame = 0.5
let csf_cycle_frames = 2.0

let next_csf ~used_csf_offset ~advance_delta =
  if abs advance_delta <> 1 then used_csf_offset
  else
    let bump = if advance_delta > 0 then -.csf_half_frame else csf_half_frame in
    Float.rem (used_csf_offset +. bump) csf_cycle_frames

let compute_estimate ~used_ingame_offset ~used_csf_offset ~advance_delta samples
    =
  let boot_sum, ingame_sum, sample_count = sum_samples samples in
  let denom = float_of_int sample_count in
  let ingame_offset =
    if advance_delta = 0 then used_ingame_offset
    else round_int (float_of_int ingame_sum /. denom)
  in
  {
    boot_offset_ms = round_int (boot_sum /. denom);
    ingame_offset;
    csf_offset = next_csf ~used_csf_offset ~advance_delta;
    sample_count;
  }

let far t ~seed_delta_frames ~advance_delta =
  abs seed_delta_frames > t.max_seed_delta
  || abs advance_delta > t.max_advance_delta

(* Rejects a Summary misread's wild miss, but never the run's first: a fresh
   run's first miss may rightly be large, and rejecting it would stall the run.
   A window carried from earlier runs is dropped instead (see {!carry}). *)
let is_outlier t ~seed_delta_frames ~advance_delta =
  t.run_samples > 0 && far t ~seed_delta_frames ~advance_delta

let window_for t ~seed_delta_frames ~advance_delta =
  if t.run_samples = 0 && far t ~seed_delta_frames ~advance_delta then reset t
  else t

let add t sample obs =
  {
    t with
    samples = take t.max_history (sample :: t.samples);
    advance_obs = take t.max_history (obs :: t.advance_obs);
    run_samples = t.run_samples + 1;
  }

let accept t ~used_boot_offset_ms ~used_ingame_offset ~used_csf_offset
    ~seed_delta_frames ~advance_delta =
  let implied_boot_offset_ms =
    float_of_int used_boot_offset_ms
    -. (float_of_int seed_delta_frames *. t.frame_duration_ms)
  in
  let implied_ingame_offset = used_ingame_offset - advance_delta in
  let state =
    add t
      { implied_boot_offset_ms; implied_ingame_offset }
      { used_ingame_offset; seed_delta_frames; advance_delta }
  in
  let estimate =
    compute_estimate ~used_ingame_offset ~used_csf_offset ~advance_delta
      state.samples
  in
  Accepted { state; estimate }

let record t ~used_boot_offset_ms ~used_ingame_offset ~used_csf_offset
    ~seed_delta_frames ~advance_delta =
  if is_outlier t ~seed_delta_frames ~advance_delta then
    Rejected_outlier { seed_delta_frames; advance_delta }
  else
    accept
      (window_for t ~seed_delta_frames ~advance_delta)
      ~used_boot_offset_ms ~used_ingame_offset ~used_csf_offset
      ~seed_delta_frames ~advance_delta
