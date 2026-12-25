(** Shared catch, Summary check, and live rolling auto-calibration builder for
    {!Wild_rng} and {!Static_rng}.

    Recomputes targets on subsequent attempts, reads Summary Page 1 & Page 2 on
    Switch misses (including fast throw-only catch with [cal_ball_row] on visual
    misses), updates rolling offsets via {!Frlg_rng.Rolling_calibrator}, and
    skips parity-locked [(seed, advance)] targets. *)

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
(** [keep_shiny_frame ~log ~species moment] keeps the frame now for good as the
    run folder's [kept-shiny-<species>-<moment>-<n>.png]
    ({!Effects.keep_run_frame}: run.json lists it, the disk cleanup keeps the
    folder) and logs its path; nothing outside a run folder. *)

val keep_if_shiny :
  log:(string -> unit) ->
  species:string ->
  Frlg_readers.Shiny_encounter_reader.reading ->
  Frlg_readers.Shiny_encounter_reader.reading
(** The battle intro's reading, as it is, after keeping the frame of a [Shiny]
    verdict ({!keep_shiny_frame}, moment ["encounter"]). *)

type policy = Pokemon_catch.Catch_state.policy
(** A catch policy. *)

type run_catch =
  log:(string -> unit) ->
  Battle_catch_steps.config ->
  policy ->
  Pokemon_catch.Catch_runner.outcome
(** How a catch is played: the live battle's, or a test's. *)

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
(** {!Wild_rng.policy_catch_steps} from a battle starter, an optional shiny
    detector ({!keep_if_shiny}) and the policy as [adapt ()] makes it at each
    battle; a shiny a reset would lose ({!Wild_rng.Shiny_needs_takeover}) is
    handed over ({!Rng_reset.hand_over}). *)

val ball_row_catch :
  ?master_ok:bool ->
  ball_row:int ->
  Battle_catch_steps.config * policy ->
  Battle_catch_steps.config * policy
(** The catch with its balls thrown from [ball_row] of the Poké Balls pocket,
    named ["row N's ball"] until the row reads. A Master Ball there is thrown
    only with [master_ok] (default [false]) or when the policy names it. *)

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
    [catch_mode] and [visual_shiny_check]; [adapt] as {!make_policy_catch}. A
    shiny is thrown [shiny_ball_row]'s ball ({!ball_row_catch}), else the plan's
    or the next best ({!Battle_ball.named_or_next_best}). *)

val check_summary :
  log:(string -> unit) ->
  species:string ->
  slot:int ->
  read_miss:bool ->
  [ `Shiny | `Not_shiny of Rng_miss_calibration.summary_miss option ]
(** From the overworld: opens [slot]'s Summary Page 1, checks the shiny star
    (keeping the frame of a shown star, {!keep_shiny_frame}, moment ["summary"],
    named for [species]), and optionally reads Page 1 & Page 2 stats on a miss.
*)

val miss_config :
  foe_species:(unit -> string option) ->
  Wild_rng_plan.catch_mode ->
  Battle_catch_steps.config
(** A visual miss's catch config: in the Safari Zone, the turn table of the
    species [foe_species] reads (else the plan's), as the fork's
    [auto_catch_safari] takes the encounter's name (PokemonFRLG_WildRng.cpp). *)

type rng_target = {
  seed : int;  (** Target 16-bit initial seed. *)
  table_delay_ms : int;  (** Seed table delay in ms for [seed]. *)
  advance : int;  (** Target RNG advance. *)
  timings : Frlg_rng.Rng_timings.t;  (** Computed waits for this target. *)
  description : string;  (** Human-readable target description for logs. *)
  adapt_policy : policy -> policy;
      (** How this target's foe changes the catch policy (its chip plan, when
          the foe's stats are known); [Fun.id] otherwise. *)
}
(** Common target projection shared by wild and static RNG auto-calibration. *)

val miss_target :
  seeds:string -> seed_shift:int -> rng_target -> Rng_miss_calibration.target
(** The attempt's target in its seed table, for a search of the states near it.
*)

type spec = {
  prefix : string;  (** Log prefix, e.g. ["Wild RNG"] or ["Static RNG"]. *)
  is_switch : bool;
      (** When [true], enables the calibration catch of a visual miss, Summary
          miss reading, and parity-lock target skipping. *)
  total_attempts : int;  (** Total attempt budget shown in attempt logs. *)
  cal_ball_row : int option;
      (** 0-based Poké Balls pocket row thrown on visual miss calibration;
          [None]: the ball the policy names. *)
  capture : Capture_plan.t;  (** Capture target, ball, and ball budget. *)
  catch_mode : Wild_rng_plan.catch_mode;  (** Catch strategy. *)
  visual_shiny_check : bool;  (** Whether battle-intro shiny detection runs. *)
  keeps_shiny : string -> bool;
      (** Whether a shiny of this species is caught; one that is not is left and
          its target set aside ({!Wild_rng.policy_catch_steps.leave_shiny}):
          left for a person, or reset when the plan skips other shinies. *)
  keep_plain : bool;
      (** {!Wild_rng.game_steps.keep_plain}. A miss is then caught and its
          Summary read and calibrated on on mGBA too. *)
  initial_boot_offset_ms : int;  (** Starting boot timing offset in ms. *)
  initial_ingame_offset : int;
      (** Starting in-game advance offset; on the Switch its odd parity is the
          starting CSF offset (one frame), which the calibrator's half-frame
          bumps then move. *)
  calibration_catch :
    species:(unit -> string option) -> Pokemon_catch.Catch_state.policy option;
      (** How a visual miss is caught for its Summary ([species] reads the foe):
          throw-only, chipped first, or Spore first with a Spore user. [None]
          leaves it uncaught and sets its target aside, unlike the fork: an
          unchanged aim would land on the same uncaught state again. *)
  initial_target : rng_target;  (** Target for attempt 1. *)
  find_target :
    boot_offset_ms:int ->
    ingame_offset:int ->
    csf_offset:float ->
    exclude_targets:(int * int) list ->
    (rng_target, string) result;
      (** Recomputes the next target after an offset update or parity skip. *)
  find_encounter : Frlg_rng.Rng_timings.t -> unit -> bool;
      (** Hard-resets, submits blind presses, and waits for battle. *)
  reset_mode : Rng_reset.mode;
      (** How the game resets, and where a shiny a reset would lose
          ({!Wild_rng.Shiny_needs_takeover}) is handed over
          ({!Rng_reset.hand_over}). *)
  calibrate_miss :
    label:string ->
    slot:int ->
    target:rng_target ->
    calibrator:Frlg_rng.Rolling_calibrator.t ->
    used_boot_offset_ms:int ->
    used_ingame_offset:int ->
    used_csf_offset:float ->
    Rng_miss_calibration.summary_miss ->
    Frlg_rng.Rolling_calibrator.t * Frlg_rng.Rolling_calibrator.estimate option;
      (** Calibrates on [slot]'s Summary miss with the offsets the attempt used.
      *)
}
(** Encounter-specific hooks supplied to {!make}. *)

type read_summary =
  log:(string -> unit) ->
  target:rng_target ->
  species:string ->
  slot:int ->
  read_miss:bool ->
  [ `Shiny of string | `Not_shiny of Rng_miss_calibration.summary_miss option ]
(** How a catch's summary is read, [target] being the attempt's. *)

val make :
  log:(string -> unit) ->
  ?show_counters:(Wire.Watch.counter list -> unit) ->
  ?initial_csf_offset:float ->
  ?calibrator:Frlg_rng.Rolling_calibrator.t ->
  ?shiny_ball_row:int ->
  ?excluded:(int * int) list ->
  ?on_exclude:(int * int -> unit) ->
  ?run_catch:run_catch ->
  ?read_foe:(unit -> string option) ->
  ?finish_catch:(Capture.destination -> bool) ->
  ?read_summary:read_summary ->
  spec ->
  Wild_rng.game_steps
(** Live {!Wild_rng.game_steps} calibrated across misses from [calibrator]
    (default empty), avoiding [excluded]; [on_exclude] is told each target set
    aside. [shiny_ball_row] as {!policy_catch_for}'s; [read_foe] reads the foe's
    name for [keeps_shiny]; [finish_catch] ends a calibration catch's dialogs.
*)
