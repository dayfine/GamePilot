(** Location-aware state machine for BDSP static legendary RNG manipulation.

    Driven by {!Bdsp_rng.Static_targets.entry_mode}: [Ramanas_slate_chamber]
    seeds [0PK] at the empty pedestal, inserts the slate, re-identifies [1PK] in
    the chamber, and triggers; [Standing_at_encounter] seeds [0PK] at the
    target's quiet spot, runs any doorway [0PK] or walk-in [1PK]
    re-identification, and triggers with the target's timeline settings. All
    game I/O is injected through {!game_steps}. *)

(** Final result of a Workflow A static RNG hunt. *)
type outcome =
  | Shiny_found of {
      attempt : int;
      hit : Bdsp_rng.Static_encounter.hit;
      reading : Bdsp_readers.Shiny_encounter_reader.reading;
    }
      (** Confirmed a shiny encounter on [attempt]; the game is left parked on
          the battle screen ready for capture. *)
  | Calibration_battle of {
      attempt : int;
      advance : int;
      reading : Bdsp_readers.Shiny_encounter_reader.reading;
    }  (** A known non-shiny battle parked for a calibration catch. *)
  | Exhausted of { attempts : int; last_reason : string }
      (** Stopped without confirming a shiny encounter after [attempts] tries,
          carrying the last failure or miss reason, or stopped at once when no
          eye template could be made ({!game_steps.ready_eye}). *)

(** Where the player's eye is watched. *)
type eye_place = Eye_template_capture.place =
  | Pedestal  (** at the empty pedestal, before the [0PK] seed search *)
  | Chamber  (** in the Mystery Space, before the [1PK] re-identification *)

type countdown = {
  label : string;  (** The counter row's label, e.g. ["Re-anchor in"]. *)
  remaining_ms : int;  (** Remaining wait time in milliseconds. *)
  until_ms : int;
      (** Target wall-clock time in Unix epoch milliseconds, for live watch-page
          ticking. *)
}
(** Live countdown metadata attached to a watch counter update. *)

val format_countdown_ms : int -> string
(** Formats a non-negative duration in milliseconds as [M:SS] or [H:MM:SS],
    rounding up partial seconds and clamping at [0:00]. *)

val format_target : Bdsp_rng.Static_encounter.hit -> string
(** Formats a planned hit's shiny type and nature (e.g. ["Star Shiny Modest"])
    for the watch page's [Target] counter. *)

val watch_counters :
  attempt:int ->
  max_attempts:int ->
  phase:string ->
  ?target:string ->
  ?countdowns:countdown list ->
  unit ->
  Wire.Watch.counter list
(** Builds the [watch.counters] items for the current attempt, phase, optional
    target description, and optional live countdowns, one row each. *)

type game_steps = {
  log : string -> unit;
      (** Writes a progress line to the watch page / run log. *)
  show_counters : Wire.Watch.counter list -> unit;
      (** Publishes live [watch.counters] updates to the watch page. *)
  freeze_player : unit -> unit;
      (** Opens the Bike key-item dialog ([+ -> Right]) so the player stands
          frozen facing South with no idle head fidgets. *)
  ready_eye : eye_place -> (unit, string) result;
      (** Makes the eye template for the place ready, cutting it from the
          player's blinks on its first use ({!Eye_template_capture}), with the
          player frozen there. An [Error] stops the hunt: without a template no
          blink can be read. *)
  recover_pedestal_seed :
    timeout_s:int -> (Pedestal_seed_finder.outcome, string) result;
      (** Recovers the confirmed 128-bit seed from [0PK] player blinks at the
          empty pedestal. *)
  enter_chamber : unit -> (unit, string) result;
      (** Dismisses the Bike dialog, inserts the slate at the pedestal, enters
          the Mystery Space, walks up to the legendary, turns South, and opens
          the Bike dialog. *)
  walk_in : unit -> (unit, string) result;
      (** Walks from the quiet spot into the encounter room or doorway. *)
  reidentify_quiet_0pk :
    base_state:Bdsp_rng.Xorshift128.state ->
    npcs:int ->
    (Bdsp_blink_rng.Static_rng_trigger.quiet_anchor, string) result;
      (** Re-identifies a [0PK] anchor with [npcs] periodic people (including
          the player), e.g. [npcs = 17] at Heatran's doorway. *)
  reidentify_in_chamber :
    base_state:Bdsp_rng.Xorshift128.state ->
    (Bdsp_blink_rng.In_chamber_reidentifier.anchor, string) result;
      (** Locks the current [1PK] advance anchor inside the Mystery Space. *)
  trigger_encounter :
    on_phase:
      (phase:string ->
      ?target:string ->
      ?countdowns:countdown list ->
      unit ->
      unit) ->
    Bdsp_blink_rng.Static_rng_trigger.config ->
    Bdsp_blink_rng.Static_rng_trigger.anchor ->
    (Bdsp_blink_rng.Static_rng_trigger.outcome, string) result;
      (** Plans the next matching shiny advance, waits (running a final [1PK]
          re-anchor or quiet-spot walk-in as needed), and fires the timed
          confirm press, reporting phase updates via [on_phase]. *)
  detect_shiny : unit -> Bdsp_readers.Shiny_encounter_reader.reading;
      (** Watches the battle opening and classifies wild shininess. *)
  soft_reset_to_pedestal : unit -> (unit, string) result;
      (** Closes and reopens the game from Switch HOME and loads back into the
          saved empty pedestal room for the next attempt. *)
}
(** Game reads and actions Workflow A performs during each attempt. *)

val run : steps:game_steps -> Static_rng_options.t -> outcome
(** Runs Workflow A for up to [opts.max_attempts] attempts using [steps]. *)

val outcome_to_result : Static_rng_options.t -> outcome -> bool * string
(** Formats an {!outcome} into the [(passed, summary_line)] pair returned by the
    checkpoint action. *)
