(** Legacy and policy catch step builders shared by FRLG RNG hunts
    ({!Rng_calibrated_steps}). *)

val capture_steps :
  log:(string -> unit) ->
  ?show_counters:(Wire.Watch.counter list -> unit) ->
  find_encounter:(unit -> bool) ->
  Capture_plan.t ->
  Capture.game_steps
(** {!Capture_steps} wired with [find_encounter], [watch.counters], and no flee.
*)

val legacy_catch :
  log:(string -> unit) ->
  ?show_counters:(Wire.Watch.counter list -> unit) ->
  find_encounter:(unit -> bool) ->
  Capture_plan.t ->
  party:int ->
  Capture.result
(** Runs {!Capture.run} under {!Frlg_battle.Battle_look.probes} with
    [find_encounter] and no flee. *)

val keep_shiny_frame : log:(string -> unit) -> species:string -> string -> unit
(** Keeps the current frame for good in the run folder as
    [kept-shiny-<species>-<moment>-<n>.png]
    ({!Summary_shiny_check.keep_shiny_frame}). *)

val keep_if_shiny :
  log:(string -> unit) ->
  species:string ->
  Frlg_readers.Shiny_encounter_reader.reading ->
  Frlg_readers.Shiny_encounter_reader.reading
(** Returns the battle intro reading unchanged after keeping the frame on a
    [Shiny] verdict ({!keep_shiny_frame}, moment ["encounter"]). *)

type policy = Pokemon_catch.Catch_state.policy
(** A catch policy. *)

type run_catch =
  log:(string -> unit) ->
  Battle_catch_steps.config ->
  policy ->
  Pokemon_catch.Catch_runner.outcome
(** How a catch battle is played: live battle or a test fake. *)

val catch_in_battle : run_catch
(** Runs {!Pokemon_catch.Catch_runner.run} under
    {!Battle_catch_steps.with_probes}. *)

val make_policy_catch :
  log:(string -> unit) ->
  reset_mode:Rng_reset.mode ->
  species:string ->
  find_encounter:(unit -> bool) ->
  visual_shiny_check:bool ->
  on_miss:(party:int -> Wild_rng.miss_catch option) ->
  ?leave_shiny:(unit -> Wild_rng.unlisted_shiny option) ->
  ?run_catch:run_catch ->
  config:Battle_catch_steps.config ->
  adapt:(unit -> policy -> policy) ->
  policy:policy ->
  unit ->
  Wild_rng.policy_catch_steps
(** Builds {!Wild_rng.policy_catch_steps} with optional shiny detection
    ({!keep_if_shiny}), per-battle [adapt], and {!Rng_reset.hand_over} when a
    reset would lose a shiny. *)

val ball_row_catch :
  ?master_ok:bool ->
  ball_row:int ->
  Battle_catch_steps.config * policy ->
  Battle_catch_steps.config * policy
(** Targets [ball_row] of the Poké Balls pocket; throws a Master Ball there only
    when [master_ok] is [true] (default [false]) or the policy names it. *)

val policy_catch_for :
  log:(string -> unit) ->
  ?reset_mode:Rng_reset.mode ->
  find_encounter:(unit -> bool) ->
  ?on_miss:(party:int -> Wild_rng.miss_catch option) ->
  ?leave_shiny:(unit -> Wild_rng.unlisted_shiny option) ->
  ?run_catch:run_catch ->
  ?adapt:(unit -> policy -> policy) ->
  ?shiny_ball_row:int ->
  catch_mode:Wild_rng_plan.catch_mode ->
  visual_shiny_check:bool ->
  Capture_plan.t ->
  Wild_rng.policy_catch_steps option
(** Selects {!Wild_rng.policy_catch_steps} or [None] (legacy throw-only) from
    [catch_mode] and [visual_shiny_check]; a shiny uses [shiny_ball_row]
    ({!ball_row_catch}), else {!Battle_ball.named_or_next_best}. *)

val miss_config :
  foe_species:(unit -> string option) ->
  Wild_rng_plan.catch_mode ->
  Battle_catch_steps.config
(** Catch config for a visual miss: in the Safari Zone, picks the turn table of
    [foe_species] (falling back to the plan's), matching the fork's
    [auto_catch_safari] in [PokemonFRLG_WildRng.cpp]. *)
