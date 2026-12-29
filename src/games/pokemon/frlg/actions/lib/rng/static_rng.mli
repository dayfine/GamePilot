(** The ["static_rng"] game action: timed Method 1 static overworld encounters
    (single-interaction static Pokémon such as the legendary birds), with Switch
    auto-calibration and Summary {!Frlg_readers.Shiny_star} confirmation.

    Ported from the static and Poké Flute Snorlax presses of
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_BlindNavigation.cpp] and
    the reset loop of [PokemonFRLG_StaticRng.cpp]. Where it differs: the fork
    listens for the shiny sound; GamePilot has no audio probe, so it checks the
    battle intro's timing or catches first, and always confirms the star. *)

(** What starts the encounter: {!Static_encounter_presses.trigger}. *)
type trigger = Static_encounter_presses.trigger =
  | Talk
  | Poke_flute
  | Walk_up
  | Talk_then_a
  | Give_sapphire

type plan = {
  species : string;  (** The static encounter species, e.g. ["zapdos"]. *)
  stats_species : string;
      (** Whose base stats a miss is searched with
          ({!Static_targets.stats_species}). *)
  tid : int;  (** Trainer ID, 0..65535. *)
  sid : int;  (** Secret ID, 0..65535. *)
  seeds : string;
      (** Seed table filename under [src/games/pokemon/frlg/assets/]. *)
  boot_offset_ms : int;
      (** Console boot timing offset in ms (-10000..10000, default 0). *)
  seed_shift : int;  (** Wrapping 16-bit seed shift (0..65535, default 0). *)
  ingame_offset : int;
      (** Advances added to the in-game wait (-99..99, default 0). *)
  frame_model : string;  (** ["mgba"] or ["switch"]. *)
  min_advance : int;  (** Minimum RNG advance searched. *)
  max_advance : int;  (** Maximum RNG advance searched. *)
  attempts : int;  (** Maximum reset attempts (1..99). *)
  capture : Capture_plan.t;
      (** Capture target, ball, and ball budget for the encounter. *)
  catch_mode : Wild_rng_plan.catch_mode;
      (** Catch strategy: [Throw_only] by default, or [Catch_policy] for
          {!Battle_catch_steps} Phase 1, Phase 2, or Spore-then-throw catching.
      *)
  visual_shiny_check : bool;
      (** When [true], run {!Frlg_readers.Shiny_encounter_detector} during the
          battle intro to skip full catch turns on visual misses. Defaults to
          [true] on ["switch"], whatever the [catch_mode], [false] otherwise. *)
  cal_ball_row : int option;
      (** 0-based row in the Poké Balls pocket thrown during fast non-shiny
          calibration catches on Switch ([None], the default: the plan's
          ["ball"]; overridable via [--options cal_ball_row=N]). *)
  catch_misses : bool;
      (** Catch each Switch miss for a calibration sample ([true] by default).
          [false]: reset at once and time another target, the offsets unchanged;
          for a console whose misses already land beside their targets. An error
          without [visual_shiny_check], which finds the misses. *)
  park_on_shiny : bool;
      (** Leave the battle at turn 1 when the intro confirms a shiny: parked for
          a person, or for a roamer fled ({!Roamer_hunt}) so the save keeps it
          roaming. *)
  shiny_ball_row : int option;
      (** With ["shiny_ball_row": "cal"], [cal_ball_row]: the catch of an intro
          that may be shiny throws that row's ball in place of the plan's
          ["ball"] (a Master Ball only when that is the plan's ball). Not with
          [park_on_shiny]. *)
  trigger : trigger;
      (** What starts the encounter ([Talk] by default), which also picks the
          in-game timing. *)
  chipper : Catch_chip_plan.chipper option;
      (** The plan's ["chipper"] ({!Catch_slots.chipper}), worked out against
          each target's foe ({!Static_targets.rng_target}); with ["throw_only"]
          it chips the misses too ({!Static_targets.miss_catch}), unless
          [chip_misses] is [false]. *)
  chip_misses : bool;
      (** [true] by default. [false] throws at a miss from its first turn: for a
          [cal_ball_row] that holds a Master Ball, which needs no chipping. *)
  max_rare_candies : int;
      (** Rare Candies a Switch miss may use ({!Calibration_candies}). *)
}
(** Decoded arguments for one ["static_rng"] action. *)

type outcome = {
  end_ : Wild_rng.end_;  (** Final outcome of the static RNG attempt loop. *)
  attempts : int;  (** Number of reset attempts executed. *)
  capture : Capture.result option;
      (** Capture result when a catch completed, else [None]. *)
}
(** Outcome of {!run}. *)

val decode :
  ?options:Run_options.t ->
  ?fallback:Wild_rng_plan.trainer_ids ->
  ?default_frame_model:string ->
  Json_field.obj ->
  (plan, Pokemon_engine.Failure.cause) result
(** Decodes a ["static_rng"] action ([frame_model] defaults to
    [default_frame_model], itself ["mgba"]). With ["species_option"] (a run
    option's key), the species is that option's value or ["species"], and its
    trigger comes from {!Static_targets} in place of ["trigger"]. *)

val named_ball : plan -> string option
(** The ball the bag must hold before the hunt: the plan's; [None] when the
    shiny is parked, or thrown at from [shiny_ball_row]. *)

val press_sequence : trigger -> Frlg_rng.Switch_rng_calibration.press_sequence
(** The calibration's press sequence that learns [trigger]'s in-game offset
    ({!Static_encounter_presses.press_sequence}): one per trigger. *)

val apply_calibration : Frlg_rng.Switch_rng_calibration.entry -> plan -> plan
(** Applies a persisted per-console Switch calibration entry to [plan]: its boot
    offset and seed shift, and the in-game offset of
    [press_sequence plan.trigger] (0 when the console has learned none). *)

val target :
  ?exclude_targets:(int * int) list ->
  ?advance_parity:Frlg_rng.Landing_parity.parity ->
  ?csf_offset:float ->
  plan ->
  (Frlg_rng.Gift_target.t, string) result
(** Searches the seed table for the soonest shiny Method 1 static target in
    [plan.min_advance .. plan.max_advance], timed for [plan.trigger] with
    {!Frame_model_calibration}, skipping [exclude_targets] and advances off
    [advance_parity]. *)

val find_encounter :
  log:(string -> unit) ->
  ?reset_mode:Rng_reset.mode ->
  ?find_battle:(unit -> bool) ->
  trigger:trigger ->
  Frlg_rng.Rng_timings.t ->
  unit ->
  bool
(** Hard-resets via {!Rng_reset.reset_and_submit} (default {!Rng_reset.Mgba}),
    submits {!Static_encounter_presses.blind_presses} for [trigger], then runs
    [find_battle] (default {!Wild_rng_steps.battle_shows}; a roamer's is
    {!Roamer_search.encounter}). *)

val live_game_steps :
  log:(string -> unit) ->
  ?reset_mode:Rng_reset.mode ->
  ?on_miss:(party:int -> Wild_rng.miss_catch option) ->
  timings:Frlg_rng.Rng_timings.t ->
  plan ->
  Wild_rng.game_steps
(** Builds live {!Wild_rng.game_steps} for [plan] and [timings], pairing
    {!find_encounter} with {!Wild_rng_steps.policy_catch_for} or
    {!Wild_rng_steps.legacy_catch}. *)

val calibrate_miss :
  log:(string -> unit) ->
  persistence:Rng_miss_calibration.persistence option ->
  plan ->
  label:string ->
  slot:int ->
  target:Rng_calibrated_steps.rng_target ->
  calibrator:Frlg_rng.Rolling_calibrator.t ->
  used_boot_offset_ms:int ->
  used_ingame_offset:int ->
  used_csf_offset:float ->
  Rng_miss_calibration.summary_miss ->
  Frlg_rng.Rolling_calibrator.t * Frlg_rng.Rolling_calibrator.estimate option
(** {!Rng_calibrated_steps.spec}'s [calibrate_miss] for [plan]: the miss is
    searched with the stats of [plan]'s [stats_species]. *)

val live_calibrated_game_steps :
  log:(string -> unit) ->
  ?reset_mode:Rng_reset.mode ->
  ?persistence:Rng_miss_calibration.persistence ->
  ?find_battle:(unit -> bool) ->
  plan ->
  Frlg_rng.Gift_target.t ->
  Wild_rng.game_steps
(** Live {!Wild_rng.game_steps} built via {!Rng_calibrated_steps.make}. A Switch
    miss caught (see [catch_misses]) moves the offsets, persisted to
    [persistence] if given; parity-locked targets are skipped. [find_battle] as
    {!find_encounter}'s. *)

val run :
  Wild_rng.game_steps -> attempts:int -> Capture_plan.t -> party:int -> outcome
(** Runs up to [attempts] timed static encounter attempts from the overworld
    with [party] members via {!Wild_rng.run}, resetting on visual misses,
    non-shiny catches or a shiny the catch did not get, until a shiny is
    confirmed on Summary. *)

val failure_code : Wild_rng.end_ -> string option
(** [None] for an end with the catch kept ({!Wild_rng.Shiny}, [Plain_kept],
    [Star_in_doubt]); a short machine code for every failure end. *)

val message : outcome -> string
(** One-line human-readable summary of [outcome]. *)
