(** The plan the final press uses, from the anchor the final [1PK] re-anchor
    locked: on [trigger_model=continuous], refined by the blinks after the lock
    ({!Bdsp_blink_rng.In_chamber_refinement}), with the reset model's plan as
    the fallback when no continuous plan is found.

    GamePilot's own code, after the timing study
    ([docs/design/BDSP-Static-Legendary-RNG.md] §10.6,
    https://github.com/dayfine/GamePilot/pull/498): late refinement takes P(hit)
    from about 0.22 to 0.66 in its simulation, and dropping the reset fallback
    would take #490's from 0.22 to 0.07. *)

type t = {
  config : Bdsp_blink_rng.Static_rng_trigger.config;
      (** The config the press is planned on: its model is the plan's. *)
  anchor : Bdsp_blink_rng.In_chamber_reidentifier.anchor;
      (** The anchor the press is planned from: the final anchor or a refinement
          of it. *)
  plan : Bdsp_blink_rng.Static_rng_trigger.plan;  (** The plan pressed. *)
}
(** The final press: what {!Bdsp_blink_rng.Static_rng_trigger.run} re-plans
    from. *)

val reset_config :
  Bdsp_blink_rng.Static_rng_trigger.config ->
  Bdsp_blink_rng.Static_rng_trigger.config
(** The config on the reset model: what a fallback from the continuous model
    plans on. *)

val refines : Bdsp_blink_rng.Static_rng_trigger.config -> bool
(** Whether {!choose} refines: on [trigger_model=continuous], for a target with
    a Pokémon model ([Timeline_single_confirm]). *)

val choose :
  log:(string -> unit) ->
  ?settings:Bdsp_blink_rng.In_chamber_refinement.settings ->
  Bdsp_blink_rng.Static_rng_trigger.config ->
  first_plan:Bdsp_blink_rng.Static_rng_trigger.plan ->
  Bdsp_blink_rng.In_chamber_reidentifier.anchor ->
  Bdsp_blink_rng.In_chamber_watch.t ->
  (t, string) result
(** The final press from the final anchor and the watch that locked it.

    When it does not {!refines}, the plan from the anchor as before.

    When it does, the target is the continuous plan's from the anchor, else the
    reset plan's, else [first_plan]'s; the refinement
    ({!Bdsp_blink_rng.In_chamber_refinement.run}, [settings] by default its
    defaults) watches until shortly before that plan's open. The press is the
    latest refinement kept, else the continuous plan from the anchor, else the
    reset plan from it (logged as a fallback), else the reset model's error.
    Logs which of these it is: the model and, for a refinement, how many were
    tried, unique and kept. *)
