(** Per-console Switch RNG calibration storage and miss-only offset refinement.

    GamePilot's own (modeled on the per-console offsets of
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngCalibration.cpp]): one
    JSON map ([switch_rng_calibration.json]) under
    {!Repo_io.Repo_files.data_dir}, keyed by console ID, each console's
    {!Switch_calibration_entry.entry}. *)

(** A console's entry: its offsets and misses, and how a miss refines them. *)
include module type of struct
  include Switch_calibration_entry
end

type store = (string * entry) list
(** Map from console ID to its persisted {!entry}, sorted by console ID. *)

val format_version : int
(** JSON schema version written by {!to_json} (3). {!of_json} also reads
    versions 1 and 2. *)

val default_path : unit -> string
(** Default path to [switch_rng_calibration.json] inside
    [Repo_io.Repo_files.data_dir "GAMEPILOT_FRLG_CONFIG" "frlg"]. *)

val to_json : store -> Yojson.Safe.t
(** Encodes a {!store} as version 3: version 2 with each console's
    ["miss_history"], ["landing_parity"], ["locations"] and ["egg_histories"]
    ({!Egg_calibration_store.to_json}) when it has them; an older version 3
    reader ignores the last two. *)

val of_json : Yojson.Safe.t -> (store, string) result
(** Decodes a version 3 calibration {!store} (["miss_history"],
    ["landing_parity"], ["locations"] and ["egg_histories"] optional), a version
    2 one (no miss history), or a version 1 one with each console's
    ["ingame_offset"] under {!Wild}. *)

val find : store -> console_id:string -> entry option
(** Looks up [console_id] in [store] (after trimming whitespace). *)

val upsert : store -> console_id:string -> entry -> store
(** Inserts or replaces [console_id] in [store], keeping entries sorted by
    console ID. *)

val load : ?path:string -> unit -> (store, string) result
(** Loads the calibration store from [path] (default {!default_path}). Returns
    [Ok []] when the file does not exist. *)

val ensure_dir : string -> (unit, string) result
(** Creates a directory and any missing parents, returning filesystem errors as
    [Error]. *)

val save : ?path:string -> store -> (unit, string) result
(** Persists [store] to [path] (default {!default_path}) as version 3, creating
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

val wall_clock_s : unit -> float
(** The wall clock in Unix seconds: a run reads it once, when it loads its
    console's calibration, and passes it as [now_s]. *)

val record_timing_miss :
  ?path:string ->
  console_id:string ->
  ?updated_at:string ->
  ?miss:Rng_miss_history.miss ->
  ?location:string ->
  now_s:float ->
  press_sequence ->
  boot_delta_ms:int ->
  ingame_delta:int ->
  unit ->
  (entry, string) result
(** Loads [path], refines [console_id]'s entry with {!refine_timing} for
    [sequence] (at [location] when given; adding [miss] to its history),
    persists the updated store, and returns the refined {!entry}. *)

val record_csf :
  ?path:string ->
  console_id:string ->
  ?updated_at:string ->
  ?location:string ->
  press_sequence ->
  float ->
  (entry, string) result
(** Loads [path], sets [console_id]'s CSF offset for [sequence] (at [location]
    when given), persists the store and returns the updated {!entry}: a restart
    keeps the half-frame bump of the rolling calibration (only the whole in-game
    total was kept before). *)

val record_excluded_target :
  ?path:string ->
  console_id:string ->
  now_s:float ->
  press_sequence ->
  location:string ->
  int * int ->
  (entry, string) result
(** Loads [path], adds [(seed, advance)] to [console_id]'s excluded targets for
    [sequence] at [location] ({!exclude_target}), persists the store and returns
    the updated {!entry}. *)

val record_egg_side :
  ?path:string ->
  console_id:string ->
  Egg_calibration_store.target ->
  Egg_calibration_histories.frame ->
  Egg_calibration_histories.t ->
  (entry, string) result
(** Loads [path], sets that side of [target] in [console_id]'s
    {!entry.egg_histories} from the histories ({!Egg_calibration_store}),
    persists the store and returns the updated {!entry}; the rest of the file is
    kept as loaded. *)

val record_landing :
  ?path:string ->
  console_id:string ->
  ?location:string ->
  press_sequence ->
  aimed:int ->
  landed:int ->
  (entry, string) result
(** Loads [path], adds a miss aimed at advance [aimed] that landed on [landed]
    to [console_id]'s landing record for [sequence] (at [location] when given;
    {!observe_landing}), persists the store and returns the updated {!entry}. *)
