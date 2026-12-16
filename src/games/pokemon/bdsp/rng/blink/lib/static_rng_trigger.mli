(** Static legendary encounter target search and [submit_at]-timed trigger.

    Given a {!Bdsp_rng.Static_targets.t}, an acceptance predicate, and a locked
    {!anchor} ([0PK] quiet spot or [1PK] chamber), searches forward for the
    earliest reachable advance, waits while renewing the input lease, opens the
    cry dialog if needed, and schedules the final confirm press via
    {!Effects.submit_at}. Implements
    [docs/design/bdsp/BDSP-Static-Legendary-RNG.md] (section 3.2). *)

type quiet_anchor = {
  base_state : Bdsp_rng.Xorshift128.state;
      (** Boot seed advances are counted from. *)
  anchor_time_ms : float;
      (** Daemon clock timestamp in ms of the last observed player blink. *)
  anchor_advance : int;  (** Advance index of the last observed player blink. *)
  fitted_tick_seconds : float;  (** Fitted player tick period in seconds. *)
  npcs : int;
      (** Periodic people in the quiet scene, including the player (1 for most
          quiet spots; 17 at Heatran's doorway). *)
}
(** [0PK] anchor locked at a quiet spot or doorway, with no Pokemon model on
    screen and no observed model blink phase. *)

(** Anchor from which {!plan} and {!run} schedule the encounter. *)
type anchor =
  | Quiet_0pk of quiet_anchor
      (** Locked under [0PK] before entering the encounter scene; the Pokemon
          model's first blink interval is drawn from the RNG after
          [white_delay_seconds]. *)
  | Chamber_1pk of In_chamber_reidentifier.anchor
      (** Locked under [1PK] in front of the spawned legendary, carrying the
          bounded Pokemon blink phase. *)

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
      (** Transition delay before timeline actors initialize. *)
  advance_delay : int;  (** Fixed advances consumed before timeline start. *)
  opening_advances : int;
      (** Advances consumed at the trigger press before [white_delay_seconds].
      *)
  aim_offset_ms : float;
      (** Calibration offset in ms added to [confirm_t_ms] under [Reset]
          (default 0.0 ms). It does not move a [Continuous] confirm; a positive
          value still opens the cry dialog that much earlier. *)
  lease_renew_seconds : float;
      (** Interval between silent {!Effects.renew_lease} calls while waiting
          (default 30.0 s). *)
  trigger_model : Static_trigger_model.t;
      (** Which timeline the confirm is counted on (default [Reset]). A
          [Direct_no_pokemon_model] target or [Quiet_0pk] anchor is always
          planned as [Reset]. *)
}
(** Configuration for {!plan} and {!run}. *)

val default_config :
  target:Bdsp_rng.Static_targets.t ->
  accept:(Bdsp_rng.Static_encounter.pokemon -> bool) ->
  config
(** Default static trigger configuration populated from [target.timeline]:
    [tsv = 0], no Synchronize, wait window [20..3000], timings shifted by
    [white_delay_seconds], zero offset, 30 s lease renewal, and [Reset]. *)

type plan = {
  hit : Bdsp_rng.Static_encounter.hit;  (** Selected target hit and Pokemon. *)
  timeline_start_advance : int;
      (** Advance at which the trigger timeline begins (entry/cry open). Under
          [Continuous], the chamber timeline's advance at the open. *)
  schedule : Bdsp_rng.Static_press_schedule.t;
      (** Exact press schedule from [timeline_start_advance] to [hit.advances]
          (under [Continuous], counts chamber events from open to confirm and
          records the minimum gap margin across the blink window). *)
  open_t_ms : float;
      (** Daemon clock timestamp in ms to begin the trigger timeline. *)
  confirm_t_ms : float;
      (** Exact daemon clock timestamp in ms passed to {!Effects.submit_at} for
          the final encounter confirm press. *)
  model : Static_trigger_model.t;  (** The model the confirm was aimed on. *)
  confirm_counts : Static_trigger_model.confirm_counts option;
      (** The advance at [confirm_t_ms] under both models, for a [Chamber_1pk]
          [Timeline_single_confirm] plan; [None] otherwise. *)
}
(** Computed encounter trigger schedule from {!plan}. *)

type outcome = {
  plan : plan;  (** The executed trigger plan. *)
  batch_done : Wire.batch_done;
      (** Daemon completion notification for the {!Effects.submit_at} press. *)
}
(** Result returned by {!run} after the timed confirm press completes. *)

val plan : config -> anchor -> (plan, string) result
(** Purely searches forward from [anchor] and computes the earliest reachable
    {!plan} without performing effects, respecting guard margins and the
    configured {!Static_trigger_model.t}. *)

val run : ?log:(string -> unit) -> config -> anchor -> (outcome, string) result
(** Computes {!plan}, waits until [open_t_ms] while renewing the lease, opens
    the cry dialog if required, and submits the timed confirm press at
    [confirm_t_ms] via {!Effects.submit_at}. *)
