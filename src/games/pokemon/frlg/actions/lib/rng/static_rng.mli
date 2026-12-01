(** The ["static_rng"] game action: timed Method 1 static overworld encounters
    (Zapdos, Articuno, Moltres, Electrode, and similar single-interaction static
    Pokémon), with optional visual battle-intro shiny detection
    ({!Frlg_readers.Shiny_encounter_detector}), Switch rolling auto-calibration
    ({!Rng_calibrated_steps.make}), and Summary {!Frlg_readers.Shiny_star}
    confirmation.

    Ported from the static encounter blind-press sequence in
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_BlindNavigation.cpp] and
    the reset loop in
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_StaticRng.cpp]
    (https://github.com/PokemonAutomation/Arduino-Source): reset, set seed on
    the title screen, load the save, hold the Start menu open for the in-game
    wait so overworld boulders do not add extra RNG advances, close the menu,
    and press A to start the encounter.

    Where it differs: the fork checks for the shiny sound in battle; GamePilot
    has no audio probe, so it either checks visual battle-intro timing
    ({!Frlg_readers.Shiny_encounter_detector}) to skip catching (or run a fast
    throw-only calibration catch on Switch) and reset on a visual miss, or
    catches directly and confirms {!Frlg_readers.Shiny_star} on Summary before
    succeeding.

    The ["poke_flute"] trigger ports the Poké Flute Snorlax encounter of
    [PokemonFRLG_BlindNavigation.cpp], its presses and its in-game timing: the
    same reset, title and continue presses, then the Snorlax presses of
    {!Static_encounter_presses.blind_presses}, timed with
    {!Frlg_rng.Rng_timings.snorlax}. *)

(** What starts the encounter: {!Static_encounter_presses.trigger}. *)
type trigger = Static_encounter_presses.trigger = Talk | Poke_flute

type plan = {
  species : string;  (** The static encounter species, e.g. ["zapdos"]. *)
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
  attempts : int;  (** Maximum reset attempts (1..99, default 1). *)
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
  cal_ball_row : int;
      (** 0-based row in the Poké Balls pocket thrown during fast non-shiny
          calibration catches on Switch (default [0], overridable via
          [--options cal_ball_row=N]). *)
  park_on_shiny : bool;
      (** Leave the battle at turn 1 when the intro confirms a shiny. *)
  trigger : trigger;
      (** What starts the encounter ([Talk] by default), which also picks the
          in-game timing. *)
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
(** Decodes ["species"], optional ["tid"], ["sid"], ["seeds"], ["frame_model"]
    (defaults to [default_frame_model], itself ["mgba"]), ["advances"],
    ["boot_offset_ms"], ["seed_shift"], ["ingame_offset"], ["attempts"],
    ["ball"], ["balls"], ["catch_mode"] (["throw_only"] | ["phase1"] |
    ["phase2"] | ["spore_ball"]), ["visual_shiny_check"], ["cal_ball_row"], and
    ["park_on_shiny"] and ["trigger"] (["talk"] | ["poke_flute"]).

    With ["species_option"] (a run option's key, ["target"] in the
    [frlg.static_rng] plans), the species is that option's value when the run
    gives one, else ["species"], and must be an encounter of {!Static_targets},
    whose trigger it takes in place of ["trigger"] ([bad_args] for a gift or an
    unknown species, naming the checkpoint to run). *)

val press_sequence : trigger -> Frlg_rng.Switch_rng_calibration.press_sequence
(** The calibration's press sequence for [trigger]: [Talk] learns
    {!Frlg_rng.Switch_rng_calibration.Static_talk}'s in-game offset,
    [Poke_flute] {!Frlg_rng.Switch_rng_calibration.Static_poke_flute}'s. *)

val apply_calibration : Frlg_rng.Switch_rng_calibration.entry -> plan -> plan
(** Applies a persisted per-console Switch calibration entry to [plan]: its boot
    offset and seed shift, and the in-game offset of
    [press_sequence plan.trigger] (0 when the console has learned none). *)

val target :
  ?exclude_targets:(int * int) list ->
  ?csf_offset:float ->
  plan ->
  (Frlg_rng.Gift_target.t, string) result
(** Reads the seed table and searches for the soonest shiny Method 1 static
    encounter target in [plan.min_advance .. plan.max_advance], timed with
    {!Frlg_rng.Rng_timings.static} for [Talk] or {!Frlg_rng.Rng_timings.snorlax}
    for [Poke_flute], with {!Wild_rng_plan.calibrated_model} ([csf_offset]
    passed on). Any [(seed, advance)] pair in [exclude_targets] (default [[]])
    is skipped. *)

val find_encounter :
  log:(string -> unit) ->
  ?reset_mode:Rng_reset.mode ->
  trigger:trigger ->
  Frlg_rng.Rng_timings.t ->
  unit ->
  bool
(** Hard-resets via {!Rng_reset.reset_and_submit} (default {!Rng_reset.Mgba}),
    submits {!Static_encounter_presses.blind_presses} for [trigger], and waits
    for {!Frlg_readers.Battle_screen.battle_shows} within
    {!Wild_rng_steps.battle_timeout_ms}. *)

val live_game_steps :
  log:(string -> unit) ->
  ?reset_mode:Rng_reset.mode ->
  ?on_miss:(party:int -> unit) ->
  timings:Frlg_rng.Rng_timings.t ->
  plan ->
  Wild_rng.game_steps
(** Builds live {!Wild_rng.game_steps} for [plan] and [timings], pairing
    {!find_encounter} with {!Wild_rng_steps.policy_catch_for} or
    {!Wild_rng_steps.legacy_catch}. *)

val live_calibrated_game_steps :
  log:(string -> unit) ->
  ?reset_mode:Rng_reset.mode ->
  ?persistence:Rng_miss_calibration.persistence ->
  plan ->
  Frlg_rng.Gift_target.t ->
  Wild_rng.game_steps
(** Live {!Wild_rng.game_steps} built via {!Rng_calibrated_steps.make} for
    static Method 1 encounters: recomputes {!target} on subsequent attempts and,
    on Switch ([plan.frame_model = "switch"]), runs fast throw-only catch with
    [cal_ball_row] on visual misses, reads Summary Page 1 & Page 2, calibrates
    via {!Rng_miss_calibration.report_and_calibrate}, persists deltas to
    [persistence] (the run's console's {!Frlg_rng.Switch_rng_calibration} entry;
    none: not persisted), and skips parity-locked targets. *)

val run :
  Wild_rng.game_steps -> attempts:int -> Capture_plan.t -> party:int -> outcome
(** Runs up to [attempts] timed static encounter attempts from the overworld
    with [party] members via {!Wild_rng.run}, resetting on visual misses or
    non-shiny catches until a shiny is confirmed on Summary. *)

val park_shiny :
  Wild_rng.game_steps -> attempts:int -> party:int -> (string, string) result
(** Calibrate visual misses and stop at turn 1 on a confirmed shiny encounter.
*)

val failure_code : Wild_rng.end_ -> string option
(** [None] for {!Wild_rng.Shiny}; a short machine code for every failure end. *)

val message : outcome -> string
(** One-line human-readable summary of [outcome]. *)
