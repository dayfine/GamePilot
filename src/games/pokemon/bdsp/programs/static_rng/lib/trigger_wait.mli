(** Live-clock countdown, [LStick] keep-awake, and optional final zero-drift
    [1PK] re-anchor before firing {!Bdsp_blink_rng.Static_rng_trigger.run}.

    GamePilot's own helper module for {!Static_rng}. Keeping a lightweight probe
    subscribed keeps {!Effects.now} advancing at 30 fps during long waits, while
    a final [1PK] re-anchor when > 180 advances remain eliminates multi-minute
    clock drift before the timed [submit_at] press. The re-anchor starts 240 s
    before the first plan's cry-dialog open, longer than the longest re-anchor
    on the console (160 s), and is given until 30 s before it
    ([timeout_seconds]), keeping the tightest anchor seen by then, so its anchor
    still leaves time to act on. It searches from 240 advances before the first
    anchor's estimate of the advance where it starts. *)

val run :
  picture:Wire.box ->
  log:(string -> unit) ->
  wall_now_ms:(unit -> int) ->
  on_phase:
    (phase:string ->
    ?target:string ->
    ?countdowns:Static_rng_workflow.countdown list ->
    unit ->
    unit) ->
  prepare_for_trigger:(unit -> unit) ->
  reidentify_with_bounds:
    (search_min:int ->
    search_max:int ->
    timeout_seconds:float ->
    (Bdsp_blink_rng.In_chamber_reidentifier.anchor, string) result) ->
  Bdsp_blink_rng.Static_rng_trigger.config ->
  Bdsp_blink_rng.In_chamber_reidentifier.anchor ->
  (Bdsp_blink_rng.Static_rng_trigger.outcome, string) result
(** Plans the next shiny advance, optionally waits and runs a final [1PK]
    re-anchor when far away, calls [prepare_for_trigger], and fires
    {!Bdsp_blink_rng.Static_rng_trigger.run}. Under [trigger_model=continuous],
    when the continuous model finds no confirm (from the first anchor, for a
    target far enough to be re-anchored, or from the final anchor) the reset
    model's plan is used instead, and the log says which model triggered; when
    the reset model finds no target from the final anchor either, its error is
    returned. Publishes live wait, re-anchor, and trigger phase updates through
    [on_phase] using [wall_now_ms] for wall-clock countdown targets. While
    waiting for a final re-anchor the page shows [Re-anchor in] and
    [Encounter (est.)] (the first plan's trigger); [Encounter (est.)] stays
    through the re-anchor, then [Encounter] counts to the final plan's trigger.
*)
