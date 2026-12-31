(** The ["wild_rng"] game action's plan: the shiny wild Pokémon to aim at, the
    trainer's IDs, the seed table and frame model to time it with, and the
    catch: the options of
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_WildRng.cpp] as plan args,
    except that the seed and advance are searched for ({!Frlg_rng.Wild_target}).
    The game's sound is on Mono and its button mode on Help (the seed column
    ["Mono / Help / A"]). *)

(** How {!Wild_rng} triggers a wild encounter after the RNG reset
    ({!Wild_encounter_method}). *)
type encounter_method = Wild_encounter_method.t =
  | Grass  (** Sweet Scent in tall grass or indoor encounter floors. *)
  | Surf  (** Sweet Scent while surfing on water. *)
  | Good_rod  (** Registered Good Rod ([Select]) facing water + bite A. *)
  | Super_rod  (** Registered Super Rod ([Select]) facing water + bite A. *)
  | Safari of Safari_zone_presses.t
      (** Sweet Scent in a Safari Zone grass area: ["grass"] at a Safari
          location. *)

(** How {!Wild_rng} catches a wild encounter once it begins. *)
type catch_mode =
  | Throw_only
      (** Existing throw-only capture loop ({!Capture.run}), default for
          backward compatibility with mGBA plans. *)
  | Catch_policy of {
      policy : Pokemon_catch.Catch_state.policy;
          (** Catching strategy executed by {!Pokemon_catch.Catch_runner.run}.
          *)
      config : Battle_catch_steps.config;
          (** FRLG battle adapter configuration ({!Battle_catch_steps.make}). *)
    }
      (** Structured weakening + status + ball-throw catch via
          {!Battle_catch_steps} and {!Pokemon_catch.Catch_runner}. *)

type t = {
  encounter_method : encounter_method;
      (** How the encounter is triggered and which encounter table is searched
          (default {!Grass}). *)
  version : string;
      (** Game version (["firered"] or ["leafgreen"], default ["firered"]) that
          selects which encounter-slots table {!slots} loads. *)
  species : string;
      (** The species to search for: ["ekans"], or one letter's Unown,
          ["unown-c"] ({!Unown_hunt.aimed}). *)
  location : string;  (** The encounter table's key: ["route_10"]. *)
  tid : int;
      (** The trainer ID: the public number on the trainer card, 0..65535. *)
  sid : int;
      (** The secret ID: the trainer's hidden second number, 0..65535; with
          [tid] it decides which PIDs are shiny. *)
  seeds : string;
      (** The seed table, a file under [src/games/pokemon/frlg/assets/] in
          FR_Eng.json's shape, measured on one save. *)
  boot_offset_ms : int;
      (** Console boot timing offset in ms applied on top of the frame model's
          fixed seed offset (from {!Frlg_rng.Switch_rng_calibration} on Switch,
          0 by default). *)
  seed_shift : int;
      (** What the save the reset boots from adds to every seed of [seeds]
          (16-bit, wrapping): where its last save left the flash sectors moves
          the boot by a few timer counts on mGBA. 0 when not given. *)
  ingame_offset : int;
      (** Advances added to the in-game wait (the fork's in-game calibration):
          on mGBA a target can land one advance late, by frame rounding. 0 when
          not given. *)
  frame_model : string;  (** ["mgba"] or ["switch"] (Frlg_rng.Rng_timings). *)
  min_seed_ms : int;
      (** The earliest seed-table row the search tries, by its delay in ms (0:
          every row). Not in the fork: on a Switch the first rows' press can
          come before the title takes input, and the blind presses then open New
          Game. *)
  min_advance : int;
      (** The first RNG advance the search tries: fewer cannot be reached in
          time after the continue screen. *)
  max_advance : int;  (** The last RNG advance the search tries. *)
  capture : Capture_plan.t;
      (** The species, the ball, the balls; its encounters are the attempts. *)
  catch_mode : catch_mode;
      (** Catch strategy: [Throw_only] by default, or [Catch_policy] for
          {!Battle_catch_steps} Phase 1, Phase 2, Spore-then-throw, or the
          Safari Zone's turns ({!Wild_encounter_method.safari_catch}). *)
  visual_shiny_check : bool;
      (** When [true], run {!Frlg_readers.Shiny_encounter_detector} during the
          wild battle intro to skip catch turns and balls on visual misses.
          Defaults to [true] when [frame_model = "switch"], whatever the
          [catch_mode], [false] otherwise. *)
  cal_ball_row : int option;
      (** 0-based row in the Poké Balls pocket thrown during fast non-shiny
          calibration catches (e.g. [1] for a Master Ball on row 1); [None], the
          default: the plan's ["ball"], found by name. *)
  keep_plain : bool;
      (** ["keep_plain"] (default [false]): a catch without the star that reads
          as [species] ends the action too, kept to breed from
          ({!Wild_rng.end_}'s [Plain_kept]). No reset follows, so Rare Candies
          its calibration used stay used. *)
  calibration_catch : Wild_calibration_catch.opening;
      (** ["calibration_catch"]: how a miss is caught for its sample. *)
}
(** Decoded arguments for one ["wild_rng"] action. *)

type trainer_ids = {
  tid : int option;
      (** Trainer ID from the environment or local config, 0..65535. *)
  sid : int option;
      (** Secret ID from the environment or local config, 0..65535. *)
}
(** Fallback trainer IDs used when neither [--options] nor the plan supplies
    [tid] or [sid]. *)

val no_trainer_ids : trainer_ids
(** No fallback trainer IDs. *)

val is_fishing : encounter_method -> bool
(** [true] for [Good_rod] and [Super_rod] (registered rod cast + bite A). *)

val encounter_method_to_string : encounter_method -> string
(** {!Wild_encounter_method.to_string}. *)

val encounter_method :
  where:string -> Json_field.obj -> (encounter_method, string) result
(** {!Wild_encounter_method.decode}: the location's Safari area is {!decode}'s.
*)

val default_seeds : string
(** Default mGBA seed table filename when ["seeds"] is omitted from a plan. *)

val default_seeds_for_model : ?version:string -> string -> string
(** Default seed table filename for a frame model: on ["switch"] the game's
    (["rng_seeds_switch_lg_eng.json"] for ["leafgreen"], else
    ["rng_seeds_switch_fr_eng.json"]), {!default_seeds} otherwise. *)

val version_of_options : Run_options.t -> string
(** ["leafgreen"] when [--options game=leafgreen], else ["firered"]. *)

val seeds_or_default :
  options:Run_options.t -> string -> string option -> string
(** The plan's [seeds], or the frame model's table for the run's game
    ({!default_seeds_for_model}, {!version_of_options}). *)

val default_frame_model : string
(** Default frame model (["mgba"]) when ["frame_model"] is omitted. *)

val frame_model_for_backend : string -> string
(** Default frame model for a daemon backend kind: ["switch"] for ["switch"],
    {!default_frame_model} otherwise. *)

val max_id : int
(** Maximum valid 16-bit trainer ID, secret ID, or seed shift ([65535]). *)

val seed_mask : int
(** Bitmask for wrapping 16-bit seeds and seed shifts ([0xffff]). *)

val max_attempts : int
(** Maximum allowed number of RNG reset attempts ([99]). *)

val max_ingame_offset : int
(** Maximum absolute value allowed for ["ingame_offset"] ([99]). *)

val opt_int :
  where:string ->
  default:int ->
  low:int ->
  high:int ->
  string ->
  Json_field.obj ->
  (int, string) result
(** Reads an optional integer field in [low..high], returning [default] when
    absent; an error for an out-of-range or non-int value. *)

val option_or_int :
  where:string ->
  options:Run_options.t ->
  default:int ->
  low:int ->
  high:int ->
  string ->
  Json_field.obj ->
  (int, string) result
(** Reads an integer in [low..high] from [--options], else {!opt_int}; an error
    when [--options] supplies a non-integer or out-of-range value. *)

val resolved_id :
  where:string ->
  options:Run_options.t ->
  fallback:int option ->
  string ->
  Json_field.obj ->
  (int, string) result
(** Resolves a trainer or secret ID from [--options], then [args], then
    [fallback]; an error if missing or outside [0..max_id]. *)

val resolved_attempts :
  where:string ->
  options:Run_options.t ->
  kind:Hunt_defaults.kind ->
  Json_field.obj ->
  (int, string) result
(** Resolves the reset attempt count from [--options attempts=N], then
    ["attempts"] in [args], defaulting to the [kind]'s tries ({!Hunt_defaults};
    [1..max_attempts]). *)

val advances : where:string -> Json_field.obj -> (int * int, string) result
(** Reads optional ["advances"] as [[min, max]] with [0 <= min <= max],
    defaulting to [(900, 4000)]. *)

val frame_model :
  ?default:string -> where:string -> Json_field.obj -> (string, string) result
(** Reads optional ["frame_model"] (["mgba"] or ["switch"]), defaulting to
    [default] (itself {!default_frame_model}). *)

val find_frame_model : string -> Frlg_rng.Rng_timings.frame_model option
(** Looks up a frame model by name (["mgba"] or ["switch"]). *)

val seed_column_of :
  seeds:string -> seed_shift:int -> (int array * int array, string) result
(** Reads the ["Mono / Help / A"] column from [seeds] under
    [src/games/pokemon/frlg/assets/], shifting every seed by [seed_shift]
    (wrapping 16-bit). *)

val default_catch_config : Battle_catch_steps.config
(** Default {!Battle_catch_steps.config} (active slot 1, bag rows 0, 30 s
    timeout). *)

val throw_only_policy : Capture_plan.t -> Pokemon_catch.Catch_state.policy
(** Degenerate {!Pokemon_catch.Catch_state.policy} with no status setter, False
    Swiper, or wall: throws [capture.ball] directly up to [capture.max_balls].
*)

val catch_mode :
  where:string ->
  options:Run_options.t ->
  Capture_plan.t ->
  Json_field.obj ->
  (catch_mode, string) result
(** Reads optional ["catch_mode"] (overridable via [--options catch_mode=...]:
    ["throw_only"] | ["phase1"] | ["phase2"] | ["spore_ball"], default
    ["throw_only"]). *)

val visual_shiny_check :
  where:string -> frame_model:string -> Json_field.obj -> (bool, string) result
(** Reads optional boolean ["visual_shiny_check"], defaulting to [true] when
    [frame_model = "switch"] (whatever the catch: a miss is caught and its
    summary read to calibrate, as the fork's WildRng and StaticRng do), [false]
    otherwise. *)

val load_trainer_ids :
  ?console_id:string -> ?game:string -> unit -> (trainer_ids, string) result
(** {!Trainer_ids.load}: the environment's ids, else [trainer_ids.json]'s (the
    console's entry for [game] first); [None] where unset, [Error] when
    malformed. *)

val named_ball : t -> string option
(** The ball the bag must hold before the hunt: the plan's; [None] in the Safari
    Zone, whose gate gives the balls. *)

val apply_calibration : Frlg_rng.Switch_rng_calibration.entry -> t -> t
(** Applies a persisted per-console Switch calibration entry to [t], combining
    [boot_offset_ms], [seed_shift] (wrapping 16-bit), and the entry's in-game
    offset for its method's sequence ({!Frlg_rng.Press_sequence.wild}) at
    [t.location], as {!Frlg_rng.Switch_rng_calibration.ingame_offset}. *)

val apply_timing_delta : boot_delta_ms:int -> ingame_delta:int -> t -> t
(** Adds [boot_delta_ms] to [t.boot_offset_ms] and [ingame_delta] to
    [t.ingame_offset]. *)

val decode :
  ?options:Run_options.t ->
  ?fallback:trainer_ids ->
  ?default_frame_model:string ->
  Json_field.obj ->
  (t, Pokemon_engine.Failure.cause) result
(** Decodes a ["wild_rng"] action. ["tid"] and ["sid"] come from [--options],
    else the plan, else [fallback]; ["frame_model"] defaults to
    [default_frame_model] (["mgba"]); the method is
    {!Wild_encounter_method.at_location}'s. *)

val encounter_slots : string
(** FireRed's encounter-slots file:
    [src/games/pokemon/frlg/assets/encounter_slots_firered.json]. *)

val encounter_slots_for : string -> string
(** Returns the encounter-slots asset path for ["leafgreen"]
    ([encounter_slots_leafgreen.json]) or FireRed ({!encounter_slots}). *)

val slots : t -> (Frlg_rng.Wild_encounter.slot array, string) result
(** Loads the encounter slots for [t.location] and [t.encounter_method] from
    {!encounter_slots_for} [t.version]. *)

val target :
  ?exclude_targets:(int * int) list ->
  ?advance_parity:Frlg_rng.Landing_parity.parity ->
  ?csf_offset:float ->
  t ->
  (Frlg_rng.Wild_target.t, string) result
(** Reads the seed table and the slots, and searches them for a shiny [species]
    ({!Frlg_rng.Wild_target}), timed for the frame model with
    {!Frame_model_calibration} ([csf_offset] passed on), off [exclude_targets]'s
    [(seed, advance)] pairs and on [advance_parity]. *)
