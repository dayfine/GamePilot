(** One console's Switch RNG calibration: the offsets its runs apply, the misses
    behind them ({!Rng_miss_history}), and how a miss refines them.
    {!Switch_rng_calibration} stores one per console and includes this module.
    The boot offset and seed shift belong to the console; the in-game offset,
    the CSF offset and the miss history belong to the console and the
    {!press_sequence}, since sequences land tens of advances apart. *)

type press_sequence = Press_sequence.t
(** The presses from the save's load to the encounter ({!Press_sequence.t}),
    each with its own in-game offset. *)

type entry = {
  boot_offset_ms : int;
      (** Console boot timing offset in ms applied on top of
          {!Rng_timings.switch}'s fixed seed offset (0 when uncalibrated). *)
  seed_shift : int;
      (** 16-bit wrapping offset added to every seed in the seed table
          (0..65535, 0 when uncalibrated). *)
  ingame_offsets : (press_sequence * int) list;
      (** In-game advance corrections added to {!Rng_timings.calibrations}'s
          [ingame_offset], one per sequence that has learned one, in
          {!Press_sequence.all} order. A sequence missing here reads as 0
          ({!ingame_offset}). *)
  csf_offsets : (press_sequence * float) list;
      (** The CSF offset (frames, in halves) the rolling calibration left for
          each sequence that has bumped one, in {!Press_sequence.all} order; a
          sequence missing here starts from its in-game offset's parity. *)
  miss_history : (press_sequence * Rng_miss_history.t) list;
      (** The misses the rolling calibration last averaged over, per sequence
          that has any, in {!Press_sequence.all} order: a run starts its window
          from them ({!miss_history}). *)
  landing_parities : (press_sequence * Landing_parity.t) list;
      (** The parity each sequence's misses keep landing on, per sequence that
          has a record ({!Landing_parity}), in {!Press_sequence.all} order. *)
  egg_histories : Egg_calibration_store.t;
      (** The egg RNG's calibration histories per target and side, saved after
          each attempt so the next run resumes them (GamePilot's own: the fork
          keeps them in memory for one run). *)
  updated_at : string;
      (** ISO-8601 UTC timestamp of the last calibration update (empty string
          when uncalibrated). *)
}
(** Persisted Switch RNG calibration offsets for one console. *)

type miss_observation = {
  target_seed : int;
      (** Expected 16-bit initial seed (0..65535) for the attempt. *)
  observed_seed : int;
      (** Actual 16-bit initial seed (0..65535) matched from the miss. *)
  target_advance : int;  (** Expected RNG advance for the attempt. *)
  observed_advance : int;  (** Actual RNG advance matched from the miss. *)
}
(** Target vs. observed RNG coordinates from one calibration miss. *)

val seed_mask : int
(** [0xffff]: seeds and the seed shift are 16-bit. *)

val empty_entry : entry
(** Zeroed calibration entry for an uncalibrated console. *)

val ingame_offset : entry -> press_sequence -> int
(** [sequence]'s in-game offset on this console, else the one of the sequence it
    starts from ({!Press_sequence.starts_from}), else 0: other sequences differ
    by tens of advances, and the calibration corrects a 0 on its first hit. *)

val with_ingame_offset : entry -> press_sequence -> int -> entry
(** [entry] with [sequence]'s in-game offset set, the others kept. *)

val csf_offset : entry -> press_sequence -> float option
(** [sequence]'s saved CSF offset, else the one of the sequence it starts from,
    as {!ingame_offset}; [None] when there is none. *)

val with_csf_offset : entry -> press_sequence -> float -> entry
(** [entry] with [sequence]'s CSF offset set, the others kept. *)

val miss_history : now_s:float -> entry -> press_sequence -> Rng_miss_history.t
(** [sequence]'s own misses recorded within {!Rng_miss_history.max_age_s} of
    [now_s] (the run's clock), newest first. Unlike {!ingame_offset}, never the
    misses of the sequence it starts from: a sequence learns its own offset at
    its first miss, so those do not describe it. *)

val with_miss_history : entry -> press_sequence -> Rng_miss_history.t -> entry
(** [entry] with [sequence]'s misses set (removed when empty), the others kept.
*)

val landing_parity : entry -> press_sequence -> Landing_parity.t option
(** [sequence]'s own landing record, never the one of the sequence it starts
    from (as {!miss_history}). *)

val locked_parity : entry -> press_sequence -> Landing_parity.parity option
(** The parity [sequence]'s targets keep to ({!Landing_parity.locked}). *)

val with_landing_parity :
  entry -> press_sequence -> Landing_parity.t option -> entry
(** [entry] with [sequence]'s landing record set ([None] removes it), the others
    kept. *)

val observe_landing :
  entry -> press_sequence -> aimed:int -> landed:int -> entry
(** [entry] with a miss aimed at advance [aimed] that landed on [landed] added
    to [sequence]'s landing record ({!Landing_parity.observe}). *)

val refine_offset :
  ?updated_at:string -> press_sequence -> entry -> miss_observation -> entry
(** Refines [seed_shift] and [sequence]'s in-game offset from an observed RNG
    miss, so later lookups predict the seed the console boots into and the
    in-game wait lands on the target advance. *)

val refine_timing :
  ?updated_at:string ->
  ?miss:Rng_miss_history.miss ->
  now_s:float ->
  press_sequence ->
  entry ->
  boot_delta_ms:int ->
  ingame_delta:int ->
  entry
(** Adds [boot_delta_ms] and [ingame_delta] to [boot_offset_ms] and [sequence]'s
    in-game offset; [seed_shift] and other sequences are kept. With [miss],
    first adds it to [sequence]'s history at the offsets used
    ({!Rng_miss_history.add}, at [now_s], the run's clock). *)

val to_calibrations : press_sequence -> entry -> Rng_timings.calibrations
(** Converts [boot_offset_ms] (rounded to {!Rng_timings.switch} frames) and
    [sequence]'s in-game offset into {!Rng_timings.calibrations}. *)
