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
  locations : ((press_sequence * string) * Location_calibration.t) list;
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
    locations = [];
    egg_histories = [];
    updated_at = "";
  }

(* [sequence]'s calibration at [location] ([empty] when it has none). *)
let located entry sequence location =
  List.assoc_opt (sequence, location) entry.locations
  |> Option.value ~default:Location_calibration.empty

let sequence_rank s =
  let rec go i = function
    | [] -> i
    | x :: rest -> if x = s then i else go (i + 1) rest
  in
  go 0 Press_sequence.all

let compare_location ((s, l), _) ((s', l'), _) =
  match compare (sequence_rank s) (sequence_rank s') with
  | 0 -> String.compare l l'
  | c -> c

(* [entry] with [sequence]'s calibration at [location] changed by [f], removed
   when empty, in {!Press_sequence.all} then location order. *)
let update_located entry sequence location f =
  let key = (sequence, location) in
  let changed = f (located entry sequence location) in
  let others = List.remove_assoc key entry.locations in
  let kept =
    if Location_calibration.is_empty changed then others
    else (key, changed) :: others
  in
  { entry with locations = List.sort compare_location kept }

let with_location entry sequence location c =
  update_located entry sequence location (fun _ -> c)

(* [sequence]'s value in [values], else the one it starts from's. *)
let learned values sequence =
  match List.assoc_opt sequence values with
  | None ->
      Option.bind (Press_sequence.starts_from sequence) (fun s ->
          List.assoc_opt s values)
  | v -> v

let sequence_ingame_offset entry sequence =
  Option.value (learned entry.ingame_offsets sequence) ~default:0

let own_ingame_offset entry sequence location =
  (located entry sequence location).Location_calibration.ingame_offset

(* The middle offset of the location's siblings that have one (the lower of two
   middles). *)
let sibling_ingame_offset entry sequence location =
  let measured =
    Sibling_locations.of_location location
    |> List.filter_map (own_ingame_offset entry sequence)
    |> List.sort compare
  in
  List.nth_opt measured ((List.length measured - 1) / 2)

(* The location's own value, else its siblings'. *)
let location_ingame_offset entry sequence location =
  match own_ingame_offset entry sequence location with
  | Some n -> Some n
  | None -> sibling_ingame_offset entry sequence location

let ingame_offset ?location entry sequence =
  match Option.bind location (location_ingame_offset entry sequence) with
  | Some n -> n
  | None -> sequence_ingame_offset entry sequence

(* [offsets] with [sequence]'s set to [value], in {!Press_sequence.all} order. *)
let with_offset offsets sequence value =
  let offset_of s =
    if s = sequence then Some value else List.assoc_opt s offsets
  in
  List.filter_map
    (fun s -> Option.map (fun o -> (s, o)) (offset_of s))
    Press_sequence.all

let with_ingame_offset ?location entry sequence offset =
  match location with
  | Some l ->
      update_located entry sequence l (fun c ->
          { c with ingame_offset = Some offset })
  | None ->
      {
        entry with
        ingame_offsets = with_offset entry.ingame_offsets sequence offset;
      }

(* A CSF offset goes with its in-game offset: a location with one of its own or
   its siblings' has its own CSF offset or none (the in-game offset's parity);
   any other takes the sequence's pair. *)
let csf_offset ?location entry sequence =
  let own l = (located entry sequence l).Location_calibration.csf_offset in
  match Option.bind location own with
  | Some c -> Some c
  | None -> (
      match Option.bind location (location_ingame_offset entry sequence) with
      | Some _ -> None
      | None -> learned entry.csf_offsets sequence)

let with_csf_offset ?location entry sequence csf =
  match location with
  | Some l ->
      update_located entry sequence l (fun c ->
          { c with csf_offset = Some csf })
  | None ->
      { entry with csf_offsets = with_offset entry.csf_offsets sequence csf }

(* Exactly [sequence]'s: a sequence that starts from another learns its own
   offset at its first miss, so the other's misses do not describe it. *)
let sequence_miss_history entry sequence =
  Option.value (List.assoc_opt sequence entry.miss_history) ~default:[]

(* A location's own misses only, as a sequence's: the console-wide misses were
   timed against another offset. *)
let miss_history ?location ~now_s entry sequence =
  (match location with
  | Some l -> (located entry sequence l).miss_history
  | None -> sequence_miss_history entry sequence)
  |> Rng_miss_history.fresh ~now_s

let with_sequence_miss_history entry sequence history =
  let others = List.filter (fun (s, _) -> s <> sequence) entry.miss_history in
  let kept = if history = [] then others else (sequence, history) :: others in
  {
    entry with
    miss_history =
      List.filter_map
        (fun s -> Option.map (fun h -> (s, h)) (List.assoc_opt s kept))
        Press_sequence.all;
  }

let with_miss_history ?location entry sequence history =
  match location with
  | Some l ->
      update_located entry sequence l (fun c ->
          { c with miss_history = history })
  | None -> with_sequence_miss_history entry sequence history

let landing_parity ?location entry sequence =
  match location with
  | Some l -> (located entry sequence l).landing_parity
  | None -> List.assoc_opt sequence entry.landing_parities

let locked_parity ?location entry sequence =
  Landing_parity.locked (landing_parity ?location entry sequence)

let with_sequence_landing_parity entry sequence record =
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

let with_landing_parity ?location entry sequence record =
  match location with
  | Some l ->
      update_located entry sequence l (fun c ->
          { c with landing_parity = record })
  | None -> with_sequence_landing_parity entry sequence record

let observe_landing ?location entry sequence ~aimed ~landed =
  Landing_parity.observe
    (landing_parity ?location entry sequence)
    ~aimed ~landed
  |> with_landing_parity ?location entry sequence

let shift_ingame_offset ?location entry sequence delta =
  with_ingame_offset ?location entry sequence
    (ingame_offset ?location entry sequence + delta)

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
let add_miss ?location ~now_s sequence entry = function
  | None -> entry
  | Some (miss : Rng_miss_history.miss) ->
      Rng_miss_history.add ~now_s ~boot_offset_ms:entry.boot_offset_ms
        ~ingame_offset:(ingame_offset ?location entry sequence)
        miss
        (miss_history ?location ~now_s entry sequence)
      |> with_miss_history ?location entry sequence

let refine_timing ?updated_at ?miss ?location ~now_s sequence entry
    ~boot_delta_ms ~ingame_delta =
  let updated_at = Option.value updated_at ~default:entry.updated_at in
  let entry = add_miss ?location ~now_s sequence entry miss in
  shift_ingame_offset ?location
    {
      entry with
      boot_offset_ms = entry.boot_offset_ms + boot_delta_ms;
      updated_at;
    }
    sequence ingame_delta

let excluded_targets ~now_s entry sequence ~location =
  (located entry sequence location).excluded_targets
  |> Excluded_targets.fresh ~now_s
  |> Excluded_targets.pairs

let exclude_target ~now_s entry sequence ~location target =
  update_located entry sequence location (fun c ->
      {
        c with
        excluded_targets = Excluded_targets.add ~now_s target c.excluded_targets;
      })

let to_calibrations ?location sequence entry =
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
    ingame_offset = float_of_int (ingame_offset ?location entry sequence);
  }
