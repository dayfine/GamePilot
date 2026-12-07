(** Per-console Switch RNG calibration storage and miss-only offset refinement.

    GamePilot's own (modeled on the per-console offsets of
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngCalibration.cpp]): one
    JSON map ([switch_rng_calibration.json]) under
    {!Repo_io.Repo_files.data_dir}, keyed by console ID. The boot offset and
    seed shift belong to the console; the in-game offset belongs to the console
    and the {!press_sequence}, since sequences land tens of advances apart. *)

type press_sequence = Press_sequence.t
(** The presses from the save's load to the encounter ({!Press_sequence.t}),
    each with its own in-game offset. *)

type entry = {
  boot_offset_ms : int;
      (** Console boot timing offset in ms applied on top of
          {!Rng_timings.switch}'s fixed seed offset (0 when uncalibrated). *)
  seed_shift : int;
      (** 16-bit wrapping offset added to every seed in the seed table
          (0..65535, 0 when uncalibrated). *)
  ingame_offsets : (press_sequence * int) list;
      (** In-game advance corrections added to {!Rng_timings.calibrations}'s
          [ingame_offset], one per sequence that has learned one, in
          {!Press_sequence.all} order. A sequence missing here reads as 0
          ({!ingame_offset}). *)
  csf_offsets : (press_sequence * float) list;
      (** The CSF offset (frames, in halves) the rolling calibration left for
          each sequence that has bumped one, in {!Press_sequence.all} order; a
          sequence missing here starts from its in-game offset's parity. *)
  updated_at : string;
      (** ISO-8601 UTC timestamp of the last calibration update (empty string
          when uncalibrated). *)
}
(** Persisted Switch RNG calibration offsets for one console. *)

type store = (string * entry) list
(** Map from console ID to its persisted {!entry}, sorted by console ID. *)

type miss_observation = {
  target_seed : int;
      (** Expected 16-bit initial seed (0..65535) for the attempt. *)
  observed_seed : int;
      (** Actual 16-bit initial seed (0..65535) matched from the miss. *)
  target_advance : int;  (** Expected RNG advance for the attempt. *)
  observed_advance : int;  (** Actual RNG advance matched from the miss. *)
}
(** Target vs. observed RNG coordinates from one calibration miss. *)

val format_version : int
(** JSON schema version written by {!to_json} (2). {!of_json} also reads version
    1. *)

val empty_entry : entry
(** Zeroed calibration entry for an uncalibrated console. *)

val ingame_offset : entry -> press_sequence -> int
(** [sequence]'s in-game offset on this console, else the one of the sequence it
    starts from ({!Press_sequence.starts_from}), else 0: other sequences differ
    by tens of advances, and the calibration corrects a 0 on its first hit. *)

val with_ingame_offset : entry -> press_sequence -> int -> entry
(** [entry] with [sequence]'s in-game offset set, the others kept. *)

val csf_offset : entry -> press_sequence -> float option
(** [sequence]'s saved CSF offset, else the one of the sequence it starts from,
    as {!ingame_offset}; [None] when there is none. *)

val with_csf_offset : entry -> press_sequence -> float -> entry
(** [entry] with [sequence]'s CSF offset set, the others kept. *)

val default_path : unit -> string
(** Default path to [switch_rng_calibration.json] inside
    [Repo_io.Repo_files.data_dir "GAMEPILOT_FRLG_CONFIG" "frlg"]. *)

val to_json : store -> Yojson.Safe.t
(** Encodes a calibration {!store} as version 2 JSON. *)

val of_json : Yojson.Safe.t -> (store, string) result
(** Decodes a version 2 calibration {!store}, or a version 1 one with each
    console's ["ingame_offset"] under {!Wild}. *)

val find : store -> console_id:string -> entry option
(** Looks up [console_id] in [store] (after trimming whitespace). *)

val upsert : store -> console_id:string -> entry -> store
(** Inserts or replaces [console_id] in [store], keeping entries sorted by
    console ID. *)

val refine_offset :
  ?updated_at:string -> press_sequence -> entry -> miss_observation -> entry
(** Refines [seed_shift] and [sequence]'s in-game offset from an observed RNG
    miss, so later lookups predict the seed the console boots into and the
    in-game wait lands on the target advance. *)

val refine_timing :
  ?updated_at:string ->
  press_sequence ->
  entry ->
  boot_delta_ms:int ->
  ingame_delta:int ->
  entry
(** Refines [boot_offset_ms] and [sequence]'s in-game offset by adding
    [boot_delta_ms] and [ingame_delta], leaving [seed_shift] and the other
    sequences' offsets unchanged. *)

val to_calibrations : press_sequence -> entry -> Rng_timings.calibrations
(** Converts [boot_offset_ms] (rounded to {!Rng_timings.switch} frames) and
    [sequence]'s in-game offset into {!Rng_timings.calibrations}. *)

val load : ?path:string -> unit -> (store, string) result
(** Loads the calibration store from [path] (default {!default_path}). Returns
    [Ok []] when the file does not exist. *)

val save : ?path:string -> store -> (unit, string) result
(** Persists [store] to [path] (default {!default_path}) as version 2, creating
    parent directories if needed. *)

val load_console :
  ?path:string -> console_id:string -> unit -> (entry option, string) result
(** Loads [console_id]'s {!entry}: the console the run drives (its
    [consoles.json] id, from [gamepilot run --console]), never a default. *)

val record_miss :
  ?path:string ->
  console_id:string ->
  ?updated_at:string ->
  press_sequence ->
  miss_observation ->
  (entry, string) result
(** Loads [path], refines [console_id]'s entry with {!refine_offset} for
    [sequence], persists the updated store, and returns the refined {!entry}. *)

val record_timing_miss :
  ?path:string ->
  console_id:string ->
  ?updated_at:string ->
  press_sequence ->
  boot_delta_ms:int ->
  ingame_delta:int ->
  unit ->
  (entry, string) result
(** Loads [path], refines [console_id]'s entry with {!refine_timing} for
    [sequence], persists the updated store, and returns the refined {!entry}. *)

val record_csf :
  ?path:string ->
  console_id:string ->
  ?updated_at:string ->
  press_sequence ->
  float ->
  (entry, string) result
(** Loads [path], sets [console_id]'s CSF offset for [sequence], persists the
    store and returns the updated {!entry}: a restart keeps the half-frame bump
    of the rolling calibration (only the whole in-game total was kept before).
*)
