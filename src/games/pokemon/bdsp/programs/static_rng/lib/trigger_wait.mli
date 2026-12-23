(** Live-clock countdown, [LStick] keep-awake, and optional final zero-drift
    [1PK] re-anchor before firing {!Bdsp_blink_rng.Static_rng_trigger.run}.

    GamePilot's own helper module for {!Static_rng}. Keeping a lightweight probe
    subscribed keeps {!Effects.now} advancing at 30 fps during long waits, while
    a final [1PK] re-anchor when > 180 advances remain eliminates multi-minute
    clock drift before the timed [submit_at] press, and the late refinement
    after it ({!Final_press_plan}) keeps re-planning on the latest blinks until
    shortly before the open. The re-anchor starts 240 s before the first plan's
    cry-dialog open, longer than the longest re-anchor on the console (160 s),
    and is given until 30 s before it ([timeout_seconds]), keeping the tightest
    anchor seen by then, so its anchor still leaves time to act on. It searches
    from 240 advances before the first anchor's estimate of the advance where it
    starts. *)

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
  ?walk_in:(unit -> (unit, string) result) ->
  reidentify_with_bounds:
    (search_min:int ->
    search_max:int ->
    timeout_seconds:float ->
    (Bdsp_blink_rng.In_chamber_reidentifier.anchor ->
    Bdsp_blink_rng.In_chamber_watch.t ->
    (Final_press_plan.t, string) result) ->
    (Final_press_plan.t, string) result) ->
  Bdsp_blink_rng.Static_rng_trigger.config ->
  Bdsp_blink_rng.Static_rng_trigger.anchor ->
  (Bdsp_blink_rng.Static_rng_trigger.outcome, string) result
(** Plans the next shiny advance, waits while keeping the lease alive, runs a
    final [1PK] re-anchor when far away on a [Chamber_1pk] anchor (or runs
    [walk_in] during the countdown on a [Quiet_0pk] timeline target), and fires
    {!Bdsp_blink_rng.Static_rng_trigger.run}. *)
