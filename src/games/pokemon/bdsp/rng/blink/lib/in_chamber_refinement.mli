(** Late refinement of the final [1PK] anchor: after the final re-anchor locks,
    keep watching the player's blinks, re-identify on the latest ones after each
    new blink, and re-plan the confirm on the continuous chamber timeline,
    keeping the latest plan for the target whose cry-dialog open is still far
    enough ahead to act on.

    Strategy d / e1 of the timing study
    ([docs/design/BDSP-Static-Legendary-RNG.md] §10.4,
    https://github.com/dayfine/GamePilot/pull/498): the anchor the re-anchor
    locks sits minutes before the press, and the player's tick wanders by
    milliseconds within a minute, so an anchor seconds before the press puts the
    confirm on the target far more often (P(hit) about 0.22 to 0.66 in the
    study's simulation). The re-identification is {!In_chamber_window.evaluate}
    on the latest [window_blinks] blinks, in a window from the locked anchor's
    first blink to the target; the plan is {!Static_rng_trigger.plan} on
    [Continuous].

    A continuous plan checks only the two ends of the Pokémon's blink-phase
    window; a phase between them can put the confirm on another advance (§10.3).
    The study found a whole-window check as a gate costs more hits than it saves
    (§10.4, strategies f and g), so none is made here.

    Not a port of fork code: the fork has no static trigger. *)

type settings = {
  window_blinks : int;
      (** The latest blinks a refinement re-identifies on (16, the study's d).
      *)
  min_blinks : int;  (** Fewest blinks a refinement re-identifies on (8). *)
  settle_seconds : float;
      (** A blink is used once it is this old (0.6 s), so a double blink is not
          read as a single one while its second half is still to come. *)
  open_margin_ms : float;
      (** A refined plan is kept only when its cry-dialog open is at least this
          far ahead (3 s, the study's margin); the watch stops this long before
          the open of the plan it keeps. *)
}
(** How the late refinement re-identifies and when it stops. *)

val default_settings : settings
(** 16 blinks (at least 8), 0.6 s settle, 3 s open margin. *)

type refined = {
  anchor : In_chamber_reidentifier.anchor;
      (** The anchor re-identified on the latest blinks. *)
  plan : Static_rng_trigger.plan;  (** Its continuous plan for the target. *)
  blinks : int;  (** How many blinks it was re-identified on. *)
}
(** A refinement kept: its anchor and the plan the press would use. *)

val refine_once :
  settings ->
  Static_rng_trigger.config ->
  base:In_chamber_reidentifier.anchor ->
  target:int ->
  now_ms:float ->
  In_chamber_watch.blinks ->
  refined option
(** One refinement, pure: the latest settled blinks at [now_ms] (daemon ms)
    re-identified from [base]'s first blink up to [target], and the continuous
    plan from that anchor. [Some] when the re-identification is unique and the
    plan is for [target] with its open at least [open_margin_ms] after [now_ms].
*)

type outcome = {
  kept : refined option;  (** The latest refinement kept, if any. *)
  evaluations : int;  (** Re-identifications tried. *)
  matched : int;  (** Of those, unique. *)
}
(** What the late refinement found by the time it stopped. *)

val run :
  log:(string -> unit) ->
  settings ->
  Static_rng_trigger.config ->
  In_chamber_watch.t ->
  base:In_chamber_reidentifier.anchor ->
  target:int ->
  open_ms:float ->
  outcome
(** Keeps polling the watch (the eye probe still subscribed, the lease renewed
    as before) and runs {!refine_once} each second a new blink has settled,
    until [open_margin_ms] before the open of the latest plan kept, or of
    [open_ms] (the plan the press falls back on) while none is. Logs each
    refinement kept: the anchor's advances, the blinks and the tick it was
    fitted on, its blink-phase window and the plan's open and confirm. *)
