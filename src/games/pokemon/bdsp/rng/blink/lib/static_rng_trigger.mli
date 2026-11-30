(** Static legendary encounter target search and [submit_at]-timed trigger.

    Given a {!Bdsp_rng.Static_targets.t} (such as Kyogre or Groudon), an
    acceptance predicate over {!Bdsp_rng.Static_encounter.pokemon}, and a locked
    {!In_chamber_reidentifier.anchor}:
    - searches forward via {!Bdsp_rng.Static_encounter.searcher} for the
      earliest reachable target advance within [min_wait_advances] and
      [max_wait_advances], and no later than [max_target_advance];
    - computes the confirm under the configured {!Static_trigger_model.t}:
      [Reset] by {!Bdsp_rng.Static_press_schedule.schedule} on a timeline
      restarted at the cry-dialog open, [Continuous] by
      {!Static_trigger_model.find_chamber_confirm} on the chamber timeline kept
      running from the anchor;
    - waits until the cry-dialog open time while silently renewing the input
      lease via {!Effects.renew_lease} every ~30 s;
    - opens the cry dialog with [A] (for [Timeline_single_confirm] targets) and
      schedules the final encounter confirm press at the exact monotonic daemon
      timestamp via {!Effects.submit_at}.

    Implements the static execution workflow from
    [docs/design/BDSP-Static-Legendary-RNG.md] (§1.4,
    https://github.com/dayfine/Arduino-Source/pull/782). Not a port of fork
    code: the fork has no static trigger; GamePilot follows Project_Xs. *)

type search_config = {
  tsv : int;  (** Trainer Shiny Value (0 suffices for shiny/stat prediction). *)
  synchronize_nature : int option;
      (** Optional Synchronize lead nature index (0-24), or [None]. *)
  min_wait_advances : int;
      (** Minimum advances after the anchor blink before target generation. *)
  max_wait_advances : int;
      (** Maximum advances after the anchor blink to search forward. *)
  max_target_advance : int option;
      (** Absolute advance (counted from the anchor's [base_state]) no target
          may lie past, whatever the anchor; [None] for no cap. *)
  accept : Bdsp_rng.Static_encounter.pokemon -> bool;
      (** Target filter predicate (e.g. shiny check). *)
}
(** Forward target-search parameters for {!plan} and {!run}. *)

type config = {
  target : Bdsp_rng.Static_targets.t;
      (** Static encounter descriptor (e.g. Kyogre, Groudon). *)
  search : search_config;  (** Search window and acceptance predicate. *)
  timings : Bdsp_rng.Static_press_schedule.timings;
      (** Cry-dialog readiness and blink-gap guard margins. *)
  white_delay_seconds : float;
      (** Transition delay before timeline actors initialize (default 0.0 s). *)
  advance_delay : int;
      (** Fixed advances consumed before timeline start (default 0). *)
  aim_offset_ms : float;
      (** Calibration offset in ms added to [confirm_t_ms] under [Reset]
          (default 0.0 ms). It does not move a [Continuous] confirm; a positive
          value still opens the cry dialog that much earlier. *)
  lease_renew_seconds : float;
      (** Interval between silent {!Effects.renew_lease} calls while waiting
          (default 30.0 s). *)
  trigger_model : Static_trigger_model.t;
      (** Which timeline the confirm is counted on (default [Reset]). A
          [Direct_no_pokemon_model] target is always planned as [Reset]. *)
}
(** Configuration for {!plan} and {!run}. *)

val default_config :
  target:Bdsp_rng.Static_targets.t ->
  accept:(Bdsp_rng.Static_encounter.pokemon -> bool) ->
  config
(** Default static trigger configuration: [tsv = 0], no Synchronize,
    [min_wait_advances = 20], [max_wait_advances = 3000], no
    [max_target_advance], {!Bdsp_rng.Static_press_schedule.default_timings},
    zero calibration offset, 30 s lease renewal and the [Reset] trigger model.
*)

type plan = {
  hit : Bdsp_rng.Static_encounter.hit;  (** Selected target hit and Pokemon. *)
  timeline_start_advance : int;
      (** Advance at which the trigger timeline begins (cry dialog open). Under
          [Continuous], the chamber timeline's advance at the open (blink phase
          at the low end of its window). *)
  schedule : Bdsp_rng.Static_press_schedule.t;
      (** Exact press schedule from [timeline_start_advance] to [hit.advances].
          Under [Continuous], [events_before_confirm] counts chamber events from
          the open to the confirm and [gap_margin_seconds] is the confirm's
          distance to the nearest event at either end of the blink window. *)
  open_t_ms : float;
      (** Daemon clock timestamp in ms to begin the trigger timeline. *)
  confirm_t_ms : float;
      (** Exact daemon clock timestamp in ms passed to {!Effects.submit_at} for
          the final encounter confirm press. *)
  model : Static_trigger_model.t;  (** The model the confirm was aimed on. *)
  confirm_counts : Static_trigger_model.confirm_counts option;
      (** The advance at [confirm_t_ms] under both models, for every
          [Timeline_single_confirm] plan; [None] for a direct trigger. *)
}
(** Computed encounter trigger schedule from {!plan}. *)

type outcome = {
  plan : plan;  (** The executed trigger plan. *)
  batch_done : Wire.batch_done;
      (** Daemon completion notification for the {!Effects.submit_at} press. *)
}
(** Result returned by {!run} after the timed confirm press completes. *)

val plan : config -> In_chamber_reidentifier.anchor -> (plan, string) result
(** Purely searches forward from [anchor] and computes the earliest reachable
    {!plan} without performing effects. Under [Continuous], a hit is reachable
    when a confirm instant, at least the open lead plus ten ticks after the
    anchor, has [hit.advances - target.advances_after_chamber_confirm] as its
    advance at both ends of the blink-phase window with every modelled event at
    least [timings.guard_seconds] away; the open press goes the dialog's
    readiness, the guard and any positive [aim_offset_ms] before it. The
    calibration offset does not move a [Continuous] confirm: the fitted delay
    already absorbs the press latency. *)

val run :
  ?log:(string -> unit) ->
  config ->
  In_chamber_reidentifier.anchor ->
  (outcome, string) result
(** Computes {!plan}, waits until shortly before [open_t_ms] while renewing the
    lease every [lease_renew_seconds], schedules the cry-dialog press at
    [open_t_ms] (for [Timeline_single_confirm]), and submits the final encounter
    confirm press at [confirm_t_ms] via {!Effects.submit_at}. When [log] is
    provided, reports the opening frame and both input batch timings after the
    confirm batch completes. *)
