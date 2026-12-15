(* One console's Switch RNG calibration: its offsets, its misses, and how a
   miss refines them (Switch_rng_calibration stores them per console). *)

type press_sequence = Press_sequence.t

type entry = {
  boot_offset_ms : int;
  seed_shift : int;
  ingame_offsets : (press_sequence * int) list;
  csf_offsets : (press_sequence * float) list;
  miss_history : (press_sequence * Rng_miss_history.t) list;
  landing_parities : (press_sequence * Landing_parity.t) list;
  egg_histories : Egg_calibration_store.t;
  updated_at : string;
}

type miss_observation = {
  target_seed : int;
  observed_seed : int;
  target_advance : int;
  observed_advance : int;
}

let seed_mask = 0xffff

let empty_entry =
  {
    boot_offset_ms = 0;
    seed_shift = 0;
    ingame_offsets = [];
    csf_offsets = [];
    miss_history = [];
    landing_parities = [];
    egg_histories = [];
    updated_at = "";
  }

(* [sequence]'s value in [values], else the one it starts from's. *)
let learned values sequence =
  match List.assoc_opt sequence values with
  | None ->
      Option.bind (Press_sequence.starts_from sequence) (fun s ->
          List.assoc_opt s values)
  | v -> v

let ingame_offset entry sequence =
  Option.value (learned entry.ingame_offsets sequence) ~default:0

(* [offsets] with [sequence]'s set to [value], in {!Press_sequence.all} order. *)
let with_offset offsets sequence value =
  let offset_of s =
    if s = sequence then Some value else List.assoc_opt s offsets
  in
  List.filter_map
    (fun s -> Option.map (fun o -> (s, o)) (offset_of s))
    Press_sequence.all

let with_ingame_offset entry sequence offset =
  {
    entry with
    ingame_offsets = with_offset entry.ingame_offsets sequence offset;
  }

let csf_offset entry sequence = learned entry.csf_offsets sequence

let with_csf_offset entry sequence csf =
  { entry with csf_offsets = with_offset entry.csf_offsets sequence csf }

(* Exactly [sequence]'s: a sequence that starts from another learns its own
   offset at its first miss, so the other's misses do not describe it. *)
let miss_history ~now_s entry sequence =
  match List.assoc_opt sequence entry.miss_history with
  | None -> []
  | Some history -> Rng_miss_history.fresh ~now_s history

let with_miss_history entry sequence history =
  let others = List.filter (fun (s, _) -> s <> sequence) entry.miss_history in
  let kept = if history = [] then others else (sequence, history) :: others in
  {
    entry with
    miss_history =
      List.filter_map
        (fun s -> Option.map (fun h -> (s, h)) (List.assoc_opt s kept))
        Press_sequence.all;
  }

let landing_parity entry sequence =
  List.assoc_opt sequence entry.landing_parities

let locked_parity entry sequence =
  Landing_parity.locked (landing_parity entry sequence)

let with_landing_parity entry sequence record =
  let others = List.remove_assoc sequence entry.landing_parities in
  let kept =
    Option.fold ~none:others ~some:(fun r -> (sequence, r) :: others) record
  in
  {
    entry with
    landing_parities =
      List.filter_map
        (fun s -> Option.map (fun r -> (s, r)) (List.assoc_opt s kept))
        Press_sequence.all;
  }

let observe_landing entry sequence ~aimed ~landed =
  Landing_parity.observe (landing_parity entry sequence) ~aimed ~landed
  |> with_landing_parity entry sequence

let shift_ingame_offset entry sequence delta =
  with_ingame_offset entry sequence (ingame_offset entry sequence + delta)

let refine_offset ?updated_at sequence entry obs =
  let seed_delta = obs.observed_seed - obs.target_seed in
  let seed_shift = (entry.seed_shift + seed_delta) land seed_mask in
  (* Landing late shortens the in-game wait, landing early lengthens it. *)
  let advance_delta = obs.target_advance - obs.observed_advance in
  let updated_at = Option.value updated_at ~default:entry.updated_at in
  shift_ingame_offset
    { entry with seed_shift; updated_at }
    sequence advance_delta

(* [miss] joins [sequence]'s history at the offsets the attempt used, before
   the deltas move them. *)
let add_miss ~now_s sequence entry = function
  | None -> entry
  | Some (miss : Rng_miss_history.miss) ->
      Rng_miss_history.add ~now_s ~boot_offset_ms:entry.boot_offset_ms
        ~ingame_offset:(ingame_offset entry sequence)
        miss
        (miss_history ~now_s entry sequence)
      |> with_miss_history entry sequence

let refine_timing ?updated_at ?miss ~now_s sequence entry ~boot_delta_ms
    ~ingame_delta =
  let updated_at = Option.value updated_at ~default:entry.updated_at in
  let entry = add_miss ~now_s sequence entry miss in
  shift_ingame_offset
    {
      entry with
      boot_offset_ms = entry.boot_offset_ms + boot_delta_ms;
      updated_at;
    }
    sequence ingame_delta

let to_calibrations sequence entry =
  let seed_offset =
    if entry.boot_offset_ms = 0 then 0.0
    else
      Float.round
        (float_of_int entry.boot_offset_ms
        /. Rng_timings.switch.frame_duration_ms)
  in
  {
    Rng_timings.no_calibrations with
    seed_offset;
    ingame_offset = float_of_int (ingame_offset entry sequence);
  }
