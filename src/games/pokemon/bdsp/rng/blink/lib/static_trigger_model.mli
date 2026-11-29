(** Which timeline a static trigger counts the final confirm on, and the
    continuous model's confirm search.

    - [Reset]: the cry-dialog open restarts the timeline: the Pokemon model
      draws a fresh blink interval at the open and the player's ticks restart
      ({!Bdsp_rng.Static_press_schedule}, the slate-insertion model reused for
      the dialog). The encounter is generated
      [Static_targets.advances_after_accept] advances after the advance at the
      confirm.
    - [Continuous]: the open changes nothing; the chamber timeline locked by the
      [1PK] anchor ({!Bdsp_rng.Static_timeline.simulate_from_phase}) keeps
      running through the dialog, and the encounter is generated
      [Static_targets.advances_after_chamber_confirm] advances after the advance
      at the confirm on that timeline.

    Not a port of fork code: the fork has no static trigger. The continuous
    model follows Project_Xs, whose [1PK] re-identification starts the timeline
    at once from the re-identified state with no countdown and counts the final
    A on it ([docs/design/BDSP-Static-Legendary-RNG.md], section 3.3). Console
    attempts on 2026-11-27 and 2026-11-29 fit it with one constant delay per
    target where the reset model needed the delay to wander. *)

(** Which timeline the final confirm is counted on. *)
type t =
  | Reset  (** Timeline restarted at the cry-dialog open (today's default). *)
  | Continuous  (** Chamber timeline kept running from the [1PK] anchor. *)

val of_string : string -> (t, string) result
(** Parses ["reset"] or ["continuous"]. *)

val to_string : t -> string
(** ["reset"] or ["continuous"]. *)

val state_at : Bdsp_rng.Xorshift128.state -> int -> Bdsp_rng.Xorshift128.state
(** The generator state [advance] advances after [base_state]. *)

val horizon_seconds : In_chamber_reidentifier.anchor -> events:int -> float
(** How long a simulation from [anchor] runs to hold [events] events: half as
    long again as that many of the anchor's fitted ticks, plus 20 s. *)

val first_chamber_advance : In_chamber_reidentifier.anchor -> int
(** The advance of the first event on the chamber timeline after [anchor]: the
    one after its last blink. *)

val chamber_events :
  In_chamber_reidentifier.anchor ->
  first_pokemon_blink_seconds:float ->
  duration_seconds:float ->
  (Bdsp_rng.Static_timeline.event list, string) result
(** The chamber timeline from [anchor]
    ({!Bdsp_rng.Static_timeline.simulate_from_phase} from
    {!first_chamber_advance}, the player ticking at the fitted tick), with the
    Pokemon model's next blink [first_pokemon_blink_seconds] after
    [anchor_time_ms], for [duration_seconds]. *)

val chamber_advances_at :
  In_chamber_reidentifier.anchor ->
  at_seconds:float ->
  (int * int, string) result
(** The next advance to be consumed at [at_seconds] after [anchor_time_ms] on
    the chamber timeline, with the Pokemon model's next blink at the low and at
    the high end of the anchor's blink-phase window. *)

type chamber_confirm = {
  confirm_seconds : float;
      (** Seconds after [anchor_time_ms] to press the final confirm. *)
  margin_seconds : float;
      (** Distance to the nearest modelled event at either end of the window. *)
}
(** A confirm instant on the continuous chamber timeline. *)

val find_chamber_confirm :
  In_chamber_reidentifier.anchor ->
  advance:int ->
  guard_seconds:float ->
  earliest_seconds:float ->
  (chamber_confirm option, string) result
(** The confirm instant, no earlier than [earliest_seconds], at which the next
    advance is [advance] at both ends of the Pokemon blink-phase window and
    every modelled event at either end is at least [guard_seconds] away: the
    middle of the safe stretch of that gap. [None] when the ends disagree on the
    gap or it is too narrow. *)

type confirm_counts = {
  reset : int;
      (** Advance at the confirm on the timeline restarted at the open. *)
  chamber_low : int;
      (** Advance at the confirm on the chamber timeline, Pokemon blink phase at
          the low end of its window. *)
  chamber_high : int;  (** The same at the high end of the window. *)
}
(** The advance at the confirm press under both models, logged on every attempt
    so console runs tell which model holds. *)

val confirm_counts :
  context:Bdsp_rng.Static_timeline.context ->
  In_chamber_reidentifier.anchor ->
  start_advance:int ->
  open_t_ms:float ->
  confirm_t_ms:float ->
  (confirm_counts, string) result
(** Counts the advance at [confirm_t_ms] on the timeline restarted at
    [open_t_ms] from [start_advance] under [context], and on the chamber
    timeline from [anchor]. *)
