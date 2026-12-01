(** Per-console Switch RNG calibration storage and miss-only offset refinement.

    GamePilot's own persistence layer (modeled on the per-console calibration
    offsets in
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngCalibration.cpp],
    https://github.com/PokemonAutomation/Arduino-Source). Persists one JSON map
    ([switch_rng_calibration.json]) under the local FRLG data directory
    ({!Repo_io.Repo_files.data_dir}) keyed by console ID, and provides pure
    {!refine_offset} math to update [(seed_shift, ingame_offset)] from a
    calibrated RNG miss without saving the game.

    The boot offset and the seed shift belong to the console: every RNG action
    shares them. The in-game offset belongs to the console {i and} the presses
    from the save's load to the encounter ({!press_sequence}): Sweet Scent and a
    Poké Flute tune land the same console's advances tens of advances apart, so
    each sequence learns its own and a miss corrects only its own.

    Version 2 of the file keeps the in-game offsets under ["ingame_offsets"],
    one per sequence:
    {[
      {"version": 2,
       "consoles": {"console-b": {"boot_offset_ms": 754, "seed_shift": 0,
                                  "ingame_offsets": {"wild": -22,
                                                     "static_poke_flute": 3},
                                  "csf_offsets": {"super_rod": 0.5},
                                  "updated_at": ""}}}
    ]}
    Version 1 kept one console-wide ["ingame_offset"]; it is read as that
    console's ["wild"] offset (the wild RNG runs learned it) and the next save
    writes version 2. *)

(** The presses from the save's load to the encounter, which decide how many
    advances the in-game wait comes out off by on one console. *)
type press_sequence =
  | Wild
      (** The ["wild_rng"] action's Sweet Scent, in grass or on water
          (["wild"]). *)
  | Super_rod
      (** The ["wild_rng"] action's registered Super Rod, its cast and timed
          hook A (["super_rod"]): the fork's fishing target, its own advances
          offset, so its correction is kept apart from Sweet Scent's. *)
  | Gift
      (** The ["gift_rng"] action: the Celadon Game Corner prize claim
          (["gift"]). *)
  | Static_talk
      (** The ["static_rng"] action's ["talk"] trigger: talking to the Pokémon
          from a Start menu hold (["static_talk"]). *)
  | Static_poke_flute
      (** The ["static_rng"] action's ["poke_flute"] trigger: waking a Snorlax
          with the Poké Flute (["static_poke_flute"]). *)

val wild_press_sequence : super_rod:bool -> press_sequence
(** The ["wild_rng"] action's presses: [Super_rod] for the Super Rod, else
    [Wild] (Sweet Scent). *)

val press_sequences : press_sequence list
(** Every {!press_sequence}, in the order the file lists them. *)

val press_sequence_name : press_sequence -> string
(** The sequence's key under ["ingame_offsets"]: ["wild"], ["gift"],
    ["static_talk"] or ["static_poke_flute"]. *)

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
          {!press_sequences} order. A sequence missing here reads as 0
          ({!ingame_offset}). *)
  csf_offsets : (press_sequence * float) list;
      (** The CSF offset (frames, in halves) the rolling calibration left for
          each sequence that has bumped one, in {!press_sequences} order: the
          in-game wait is the in-game offset less it. Optional in the file
          (["csf_offsets"]); a sequence missing here starts from its in-game
          offset's parity. *)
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
(** [sequence]'s in-game offset on this console; 0 when it has learned none. 0,
    not another sequence's offset: the sequences differ by tens of advances on
    one console (wild -22 and Poké Flute +3 on the same Switch), and the rolling
    calibration corrects a 0 on its first hit. *)

val with_ingame_offset : entry -> press_sequence -> int -> entry
(** [entry] with [sequence]'s in-game offset set, the others kept. *)

val csf_offset : entry -> press_sequence -> float option
(** [sequence]'s saved CSF offset; [None] when it has none. *)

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
    miss:
    - [seed_shift] shifts by [(observed_seed - target_seed)] modulo 65536 so
      future lookups predict the seed the console actually boots into;
    - the in-game offset shifts by [(target_advance - observed_advance)] so
      landing late shortens the in-game wait and landing early lengthens it. *)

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
