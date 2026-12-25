(** The misses one console's rolling calibration averaged over, kept across runs
    for one press sequence.

    GamePilot's own: the fork's rolling history
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngCalibration.cpp])
    lives in memory, so each run's first correction rests on one miss. A sample
    is the console's calibration offsets the miss implied, not the plan's
    totals, so plans with other offsets share it. *)

type sample = {
  boot_offset_ms : float;
      (** The console's boot offset (ms) this miss implied: the one the attempt
          used, moved by the seed it hit. *)
  ingame_offset : int;
      (** The sequence's in-game offset this miss implied: the one the attempt
          used, moved by the advance it hit. *)
  recorded_at_s : float;  (** When the miss was recorded, in Unix seconds. *)
  candidates : (float * int) list;
      (** Every state the miss matched, as the [(boot_offset_ms, ingame_offset)]
          it implied, this one included, so a later run rebuilds the offset
          scores ({!Rolling_calibrator.carry}); [[]] (a history saved before
          they were kept) stands for this one alone. *)
}
(** One miss of the rolling window, in console-calibration terms. *)

type t = sample list
(** A sequence's misses, newest first, at most {!max_samples}. *)

type miss = {
  boot_shift_ms : float;
      (** The miss's implied boot offset minus the one the attempt used. *)
  ingame_shift : int;
      (** The miss's implied in-game offset minus the one the attempt used. *)
  candidate_shifts : (float * int) list;
      (** Every matched state's implied offsets minus the ones the attempt used,
          as [(boot ms, advances)]. *)
  window_size : int;
      (** The rolling window's sample count with this miss
          ({!Rolling_calibrator.estimate}'s [sample_count]) plus the saved
          misses still waiting ({!Rolling_calibrator.saved_waiting}): the
          history keeps the newest that many, at most {!max_samples}. *)
}
(** One accepted miss, as the rolling calibration saw it. *)

val max_samples : int
(** {!Rolling_calibrator.max_history_length}: the window's length. *)

val max_age_s : float
(** Samples older than this (14 days) are dropped: the console's timing may have
    drifted, and a stale window would pull the first correction back. *)

val fresh : now_s:float -> t -> t
(** The samples recorded within {!max_age_s} of [now_s], at most {!max_samples}.
*)

val add :
  now_s:float -> boot_offset_ms:int -> ingame_offset:int -> miss -> t -> t
(** [t] with [miss] added as the newest sample, recorded at [now_s]: its offsets
    are the console's [boot_offset_ms] and [ingame_offset] the attempt used,
    moved by the miss's shifts. Keeps the newest [miss.window_size] fresh
    samples, at most {!max_samples}. *)

val window :
  boot_base_ms:int -> ingame_base:int -> t -> Rolling_calibrator.sample list
(** The samples as a run's rolling window, whose offsets are the plan's base
    offsets plus the console's calibration: [boot_base_ms] and [ingame_base] are
    the run's offsets minus the console's saved ones. *)

val to_json : t -> Yojson.Safe.t
(** A JSON list of [{"boot_offset_ms", "ingame_offset", "recorded_at_s"}]
    objects, newest first, each with ["candidates"], a list of
    [[boot_offset_ms, ingame_offset]] pairs, when it has any. *)

val of_json : ctx:string -> Yojson.Safe.t -> (t, string) result
(** Decodes {!to_json}'s list, ["candidates"] optional; [ctx] names it in
    errors. *)
