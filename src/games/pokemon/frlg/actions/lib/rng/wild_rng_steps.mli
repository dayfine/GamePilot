(** What the ["wild_rng"] action does in the game: the hard reset and the blind
    presses that pick the seed and reach the advance, then the catch's summary.

    Ported from the Sweet Scent and registered-rod blind sequences of
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_BlindNavigation.cpp] and
    the no-battle reset of [PokemonFRLG_WildRng.cpp], as one batch from the
    reset. GamePilot has no audio, so the catch's summary
    ({!Frlg_readers.Shiny_star}) replaces the fork's shiny sound. *)

val title_presses : Frlg_rng.Rng_timings.t -> Wire.command list
(** From the reset: the title screen's wait, A held 3 s (the seed), the continue
    screen's rest, A (continue, cooled down for [t.recap_delay_ms], where the
    1-advance/frame [csf_offset] parity shift applies) and B (the recap). Shared
    with {!Gift_rng} and {!Static_rng}. *)

val blind_presses : Frlg_rng.Rng_timings.t -> Wire.command list
(** From the reset: {!title_presses}, then Start, the party, the last member's
    menu and Sweet Scent, its A after the in-game wait. The Sweet Scent user is
    the party's last member, Sweet Scent its menu's second row. *)

val safari_presses :
  Safari_zone_presses.t -> Frlg_rng.Rng_timings.t -> Wire.command list
(** From the reset to a Safari Zone grass area's Sweet Scent: {!title_presses},
    {!Safari_zone_presses.presses}, then {!blind_presses}'s Sweet Scent with one
    Down more (the Safari Start menu's RETIRE) and the route's time out of its
    wait. *)

val super_rod_presses :
  ?rng_wait_ms:int -> Frlg_rng.Rng_timings.t -> Wire.command list
(** From the reset, as the fork's registered rod use: {!title_presses},
    [rng_wait_ms] (default 0), the cast facing water, and A on "on the hook!" at
    [t.ingame_delay_ms] from the Continue A. *)

val fishing_rng_wait_ms : reset:int -> int
(** The wait before the [reset]-th cast (from 0): 50 ms times [reset mod 21], so
    the bite roll varies from reset to reset. *)

val blind_presses_for :
  Wild_rng_plan.encounter_method -> Frlg_rng.Rng_timings.t -> Wire.command list
(** Selects {!blind_presses} for [Grass] / [Surf] (Sweet Scent),
    {!safari_presses} for [Safari], or {!super_rod_presses} for [Good_rod] /
    [Super_rod]. *)

val find_encounter :
  log:(string -> unit) ->
  ?reset_mode:Rng_reset.mode ->
  ?encounter_method:Wild_rng_plan.encounter_method ->
  ?fishing_resets:int ref ->
  Frlg_rng.Rng_timings.t ->
  unit ->
  bool
(** The reset ({!Rng_reset.reset_and_submit}, default {!Rng_reset.Mgba}),
    {!blind_presses_for} [encounter_method] (default [Grass]), and the wild
    battle's screen within {!battle_timeout_ms}. A [Good_rod] or [Super_rod]
    cast with no bite resets with the next wait (in [fishing_resets]), up to 21.
*)

val battle_shows : unit -> bool
(** Waits up to {!battle_timeout_ms} for the battle screen. *)

val battle_timeout_ms : int
(** 20 s: how long after the last press the wild battle's screen may take to
    show before the attempt fails. *)

val game_steps :
  log:(string -> unit) ->
  ?show_counters:(Wire.Watch.counter list -> unit) ->
  ?reset_mode:Rng_reset.mode ->
  ?encounter_method:Wild_rng_plan.encounter_method ->
  Frlg_rng.Rng_timings.t ->
  Capture_plan.t ->
  Capture.game_steps
(** {!Capture_steps}' throws and catch, with {!find_encounter} for the
    encounter, and no flee: a foe that is not the target is left in its battle,
    and the next attempt's reset ends it. *)

val legacy_catch :
  log:(string -> unit) ->
  ?show_counters:(Wire.Watch.counter list -> unit) ->
  find_encounter:(unit -> bool) ->
  Capture_plan.t ->
  party:int ->
  Capture.result
(** Runs {!Capture.run} under {!Frlg_battle.Battle_look.probes} with
    [find_encounter] and no flee. Shared by {!Wild_rng} and {!Static_rng}. *)

val policy_catch_for :
  log:(string -> unit) ->
  ?reset_mode:Rng_reset.mode ->
  find_encounter:(unit -> bool) ->
  ?on_miss:(party:int -> Wild_rng.miss_catch option) ->
  catch_mode:Wild_rng_plan.catch_mode ->
  visual_shiny_check:bool ->
  Capture_plan.t ->
  Wild_rng.policy_catch_steps option
(** Selects {!Wild_rng.policy_catch_steps} or [None] (legacy throw-only) from
    [catch_mode] and [visual_shiny_check], using [find_encounter] to start each
    battle. Shared by {!Wild_rng} and {!Static_rng}. *)

val policy_catch_steps :
  log:(string -> unit) ->
  species:string ->
  ?reset_mode:Rng_reset.mode ->
  ?encounter_method:Wild_rng_plan.encounter_method ->
  timings:Frlg_rng.Rng_timings.t ->
  ?visual_shiny_check:bool ->
  ?on_miss:(party:int -> Wild_rng.miss_catch option) ->
  config:Battle_catch_steps.config ->
  policy:Pokemon_catch.Catch_state.policy ->
  unit ->
  Wild_rng.policy_catch_steps
(** Builds {!Wild_rng.policy_catch_steps} combining {!find_encounter}, optional
    {!Frlg_readers.Shiny_encounter_detector.detect}, {!Battle_catch_steps.make}
    with {!Pokemon_catch.Catch_runner.run}, and {!Capture_steps.finish_catch}.
*)

val check_summary :
  log:(string -> unit) ->
  species:string ->
  slot:int ->
  read_miss:bool ->
  [ `Shiny | `Not_shiny of Rng_miss_calibration.summary_miss option ]
(** From the overworld: checks [slot]'s Summary star (a shown star's frame is
    kept, {!Rng_calibrated_steps.keep_shiny_frame}); when not shiny and
    [read_miss], also reads the miss from Pages 1 and 2. Closes back to the
    overworld. *)

val shiny_at : log:(string -> unit) -> species:string -> int -> string option
(** From the overworld: slot's member's summary, its first page's star read
    ({!Summary_shiny_check.check_caught}: with the star, the species caught,
    which may not be the target [species], and its frame kept), back to the
    overworld. Fails as [no_party], [no_member_menu] or [no_summary]. *)

val star_at :
  log:(string -> unit) -> species:string -> int -> Wild_rng.summary_reading
(** {!shiny_at} as {!Wild_rng.game_steps}' [summary_at], a plain catch's species
    not read. *)

val calibrate_wild_miss :
  log:(string -> unit) ->
  Wild_rng_plan.t ->
  is_switch:bool ->
  ?persistence:Rng_miss_calibration.persistence ->
  ?max_rare_candies:int ->
  label:string ->
  slot:int ->
  target:Rng_calibrated_steps.rng_target ->
  calibrator:Frlg_rng.Rolling_calibrator.t ->
  used_boot_offset_ms:int ->
  used_ingame_offset:int ->
  used_csf_offset:float ->
  Rng_miss_calibration.summary_miss ->
  Frlg_rng.Rolling_calibrator.t * Frlg_rng.Rolling_calibrator.estimate option
(** A wild miss's calibration ({!Rng_candy_refinement.calibrate}) against the
    plan's slot table, with up to [max_rare_candies] (default 0) on the catch in
    [slot] while several states match. Persisted only when [is_switch]. A catch
    of the target's species logs its origin ({!Catch_origins}). *)

val keeps_shiny :
  log:(string -> unit) ->
  open_stage:(string -> (string option, string) result) ->
  Wild_rng_plan.t ->
  string ->
  bool
(** Whether the hunt catches a shiny of this species: in the Safari Zone the
    plan's own, and another Safari target while the save needs one
    ([open_stage], {!Checkpoint_game.config}; not known: left and logged); every
    shiny elsewhere. *)

val live_calibrated_game_steps :
  log:(string -> unit) ->
  ?reset_mode:Rng_reset.mode ->
  ?persistence:Rng_miss_calibration.persistence ->
  ?max_rare_candies:int ->
  open_stage:(string -> (string option, string) result) ->
  Wild_rng_plan.t ->
  Frlg_rng.Wild_target.t ->
  Wild_rng.game_steps
(** Live {!Wild_rng.game_steps} built via {!Rng_calibrated_steps.make} for wild
    encounters. On Switch a miss's correction is persisted to [persistence] (the
    run's console's entry; none: not persisted), after up to [max_rare_candies]
    Rare Candies ({!calibrate_wild_miss}). *)
