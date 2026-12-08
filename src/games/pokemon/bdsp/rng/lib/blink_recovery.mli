(** Pure step-wise RNG state recovery from NPC blinks: estimates thresholds,
    solves once enough rolls arrive, holds and confirms a provisional state,
    then anchors the advance clock on the newest blink.

    Ported from
    [PokemonBDSP/Programs/RngManipulation/PokemonBDSP_BlinkRecovery.{h,cpp}].
    I/O, polling waits, keep-awake nudges and sample retention stay in the
    caller (window trimming is returned via {!outcome.discard_before}). *)

type config = {
  npcs : int;  (** NPCs sharing the RNG; one advance each per tick. *)
  min_rolls_to_try : int;  (** Minimum total rolls before attempting a solve. *)
  confirmation_events : int;
      (** Rolls past the provisional state before checking, and consecutive
          failed solves before dropping it. *)
  window_events : int;  (** Rolls kept while searching, across all watchers. *)
  max_failed_windows : int;
      (** The attempt gives up after this many windows of failed solves. *)
  liveness_timeout_seconds : int;  (** Gives up when no blinks arrive at all. *)
  reanchor_blinks : int;  (** {!Blink_reanchor}'s run of newest blinks. *)
  reanchor_search_radius : int;
      (** Maximum advance offset searched when re-anchoring the clock. *)
}
(** Decision parameters for blink recovery (polling and I/O stay in caller). *)

val default_config : config
(** Default recovery parameters: 2 NPCs, 44 rolls, 6 to confirm, window 52, 3
    failed windows, 1 h liveness timeout, 6 re-anchor blinks within 600. *)

type recovery = {
  state : Xorshift128.state;  (** Before the first watched roll. *)
  clock : Advance_clock.t;  (** Anchored on the newest blink. *)
  events : int;  (** Rolls the confirming solve used. *)
  thresholds : float list;  (** Per watcher, frozen at the first solve. *)
  slots : int list;  (** Each watcher's place in the NPCs' order. *)
  anchor_stream : int;  (** The watcher whose blink anchors the clock. *)
}
(** Confirmed RNG recovery result. *)

(** Why a {!poll} pass kept collecting without solving or giving up. *)
type waiting =
  | No_samples  (** A watcher has no samples yet. *)
  | No_threshold  (** A watcher's blink threshold cannot be estimated yet. *)
  | Not_fresh  (** No watcher saw a new blink since the last pass. *)
  | Too_few_blinks  (** The busiest watcher has fewer than three. *)
  | No_tick_fit  (** Blinks did not fit the expected tick cadence. *)
  | Confirming  (** Too few rolls past the provisional state yet. *)
  | Too_few_rolls  (** Fewer than [min_rolls_to_try]. *)
  | Unsolved  (** The solve failed, and no held state was dropped. *)

(** Decision returned by one {!poll} pass. *)
type decision =
  | Keep_collecting of waiting  (** Keep gathering blink samples. *)
  | Provisional of { state : Xorshift128.state; events : int }
      (** First candidate state held for confirmation. *)
  | Changed of { state : Xorshift128.state; events : int }
      (** A different state replaced the provisional one. *)
  | Dropped
      (** The provisional state stopped solving: a blink was probably misread.
      *)
  | Confirmed of recovery  (** Candidate state confirmed and clock anchored. *)
  | Gave_up of string  (** Recovery aborted with a human-readable reason. *)

type outcome = {
  decision : decision;  (** What this poll pass decided. *)
  events : int option;  (** Rolls in the streams, once they were built. *)
  discard_before : float option;
      (** Cutoff timestamp for watchers to drop older samples before the next
          poll, sliding to the newest [window_events] blinks when unheld. *)
}
(** Result of one {!poll} pass. *)

type t
(** The loop's state between polls. *)

val start : config -> watchers:int -> now:float -> t
(** Before the first poll; [now] starts the liveness timeout. *)

val poll :
  t -> now:float -> Blink_extraction.match_sample list list -> t * outcome
(** One pass of the loop over every watcher's samples so far (in watcher order,
    each oldest first). After [Confirmed] or [Gave_up] the attempt is over. *)
