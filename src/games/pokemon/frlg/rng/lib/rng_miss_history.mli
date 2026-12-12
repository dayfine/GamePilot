(** The misses one console's rolling calibration averaged over, kept across runs
    for one press sequence.

    GamePilot's own: the fork's rolling history
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngCalibration.cpp])
    lives in memory, so every run's first correction rests on one miss. Each
    sample is stored as the console's calibration offsets the miss implied
    ({!Switch_rng_calibration.entry}'s [boot_offset_ms] and in-game offset), not
    the plan's totals, so runs whose plans carry other base offsets or target
    other seeds share it. *)

type sample = {
  boot_offset_ms : float;
      (** The console's boot offset (ms) this miss implied: the one the attempt
          used, moved by the seed it hit. *)
  ingame_offset : int;
      (** The sequence's in-game offset this miss implied: the one the attempt
          used, moved by the advance it hit. *)
  recorded_at_s : float;  (** When the miss was recorded, in Unix seconds. *)
}
(** One miss of the rolling window, in console-calibration terms. *)

type t = sample list
(** A sequence's misses, newest first, at most {!max_samples}. *)

type miss = {
  boot_shift_ms : float;
      (** The miss's implied boot offset minus the one the attempt used. *)
  ingame_shift : int;
      (** The miss's implied in-game offset minus the one the attempt used. *)
  window : int;
      (** How many samples the rolling window holds with this miss
          ({!Rolling_calibrator.estimate}'s [sample_count]): the history keeps
          as many, so it stays the window, including after the window dropped
          older samples ({!Rolling_calibrator.carry},
          {!Rolling_calibrator.reset}). *)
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
    moved by the miss's shifts. Keeps the newest [miss.window] fresh samples. *)

val window :
  boot_base_ms:int -> ingame_base:int -> t -> Rolling_calibrator.sample list
(** The samples as a run's rolling window, whose offsets are the plan's base
    offsets plus the console's calibration: [boot_base_ms] and [ingame_base] are
    the run's offsets minus the console's saved ones. *)

val to_json : t -> Yojson.Safe.t
(** A JSON list of [{"boot_offset_ms", "ingame_offset", "recorded_at_s"}]
    objects, newest first. *)

val of_json : ctx:string -> Yojson.Safe.t -> (t, string) result
(** Decodes {!to_json}'s list; [ctx] names it in errors. *)
