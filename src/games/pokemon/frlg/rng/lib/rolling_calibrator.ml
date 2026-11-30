(* Port of the 10-attempt rolling calibration history from
   PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngCalibration.cpp. *)

type sample = {
  implied_boot_offset_ms : float;
  implied_ingame_offset : int;
  seed_exact : bool;
  used_boot_offset_ms : int;
  used_ingame_offset : int;
}

type advance_obs = {
  used_ingame_offset : int;
  seed_delta_frames : int;
  advance_delta : int;
}

type estimate = {
  boot_offset_ms : int;
  ingame_offset : int;
  sample_count : int;
}

type t = {
  max_history : int;
  frame_duration_ms : float;
  max_seed_delta : int;
  max_advance_delta : int;
  samples : sample list;
  advance_obs : advance_obs list;
}

type outcome =
  | Accepted of { state : t; estimate : estimate }
  | Rejected_outlier of { seed_delta_frames : int; advance_delta : int }

let max_history_length = 10
let max_seed_delta_frames = 30
let max_advance_delta = 50
let min_parity_lock_samples = 3
let min_boot_samples = 3
let min_seed_exact_samples = 3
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
  }

let empty = create ()
let count t = List.length t.samples
let samples t = t.samples
let reset t = { t with samples = []; advance_obs = [] }

let rec take n = function
  | [] -> []
  | _ when n <= 0 -> []
  | x :: xs -> x :: take (n - 1) xs

let opt_max acc v = Some (Option.fold ~none:v ~some:(max v) acc)
let opt_min acc v = Some (Option.fold ~none:v ~some:(min v) acc)

let step_bounds (max_neg, min_pos) o =
  if o.advance_delta = -1 then (opt_max max_neg o.used_ingame_offset, min_pos)
  else (max_neg, opt_min min_pos o.used_ingame_offset)

let bracket_bounds obs = List.fold_left step_bounds (None, None) obs
let hit_target_advance o = o.seed_delta_frames = 0 && o.advance_delta = 0

let parity_locked t =
  let recent = take min_parity_lock_samples t.advance_obs in
  List.length recent = min_parity_lock_samples
  && (not (List.exists hit_target_advance t.advance_obs))
  && List.for_all (fun o -> abs o.advance_delta = 1) recent
  &&
  match bracket_bounds recent with
  | Some max_neg, Some min_pos -> max_neg <= min_pos
  | _ -> false

let round_int x = int_of_float (Float.round x)

let median ints =
  let sorted = Array.of_list (List.sort compare ints) in
  let n = Array.length sorted in
  let mid = float_of_int (sorted.((n - 1) / 2) + sorted.(n / 2)) in
  round_int (mid /. 2.0)

(* A hit needs the seed exact, and off-seed boots also missed in-game frames
   (2026-11-29-10-shiny-shellder-testing-4: their implied offsets ran 3 adv
   above the seed-exact ones), so only seed-exact samples move the in-game
   offset: their median, with the offset the window started from standing in
   for the missing ones until there are {!min_seed_exact_samples}, so one
   seed-exact outlier cannot move it alone (testing-7: one sample at -4 adv
   moved 23 to 27). *)
let ingame_estimate samples =
  let exact =
    List.filter_map
      (fun s -> if s.seed_exact then Some s.implied_ingame_offset else None)
      samples
  in
  let prior =
    match List.rev samples with s :: _ -> s.used_ingame_offset | [] -> 0
  in
  let missing = max 0 (min_seed_exact_samples - List.length exact) in
  median (List.init missing (fun _ -> prior) @ exact)

(* One cold boot's jitter moved the boot offset a whole frame (run 3's first
   sample), so it holds until the window has a few samples, then is their
   mean. *)
let boot_estimate samples ~(latest : sample) ~sample_count =
  if sample_count < min_boot_samples then latest.used_boot_offset_ms
  else
    let sum =
      List.fold_left (fun acc s -> acc +. s.implied_boot_offset_ms) 0.0 samples
    in
    round_int (sum /. float_of_int sample_count)

let compute_estimate ~latest samples =
  let sample_count = List.length samples in
  {
    boot_offset_ms = boot_estimate samples ~latest ~sample_count;
    ingame_offset = ingame_estimate samples;
    sample_count;
  }

let is_outlier t ~seed_delta_frames ~advance_delta =
  abs seed_delta_frames > t.max_seed_delta
  || abs advance_delta > t.max_advance_delta

let record t ~used_boot_offset_ms ~used_ingame_offset ~seed_delta_frames
    ~advance_delta =
  if is_outlier t ~seed_delta_frames ~advance_delta then
    Rejected_outlier { seed_delta_frames; advance_delta }
  else
    let implied_boot_offset_ms =
      float_of_int used_boot_offset_ms
      -. (float_of_int seed_delta_frames *. t.frame_duration_ms)
    in
    let implied_ingame_offset = used_ingame_offset - advance_delta in
    let sample =
      {
        implied_boot_offset_ms;
        implied_ingame_offset;
        seed_exact = seed_delta_frames = 0;
        used_boot_offset_ms;
        used_ingame_offset;
      }
    in
    let obs = { used_ingame_offset; seed_delta_frames; advance_delta } in
    let next_samples = take t.max_history (sample :: t.samples) in
    let next_obs = take t.max_history (obs :: t.advance_obs) in
    let estimate = compute_estimate ~latest:sample next_samples in
    Accepted
      {
        state = { t with samples = next_samples; advance_obs = next_obs };
        estimate;
      }
