(** The [(seed, advance)] targets a console's misses at one location said to
    avoid, kept across runs. GamePilot's own: a miss that leaves the offsets
    unchanged would land on the same Pokémon again from the same aim
    ({!Rolling_calibrator.exclusions_after_miss}), and the next run starts from
    those offsets, so it must not pick that target first either. *)

type target = {
  seed : int;  (** The target's 16-bit initial seed. *)
  advance : int;  (** The target's advance. *)
  recorded_at_s : float;  (** When it was excluded, in Unix seconds. *)
}
(** One excluded target. *)

type t = target list
(** Newest first, at most {!max_targets}. *)

val max_targets : int
(** How many are kept ({!Rng_miss_history.max_samples}): older ones may be good
    again once the offsets moved. *)

val fresh : now_s:float -> t -> t
(** Those excluded within {!Rng_miss_history.max_age_s} of [now_s], at most
    {!max_targets}, as misses are aged. *)

val pairs : t -> (int * int) list
(** The [(seed, advance)] pairs a target search avoids. *)

val add : now_s:float -> int * int -> t -> t
(** {!fresh} [t] with [(seed, advance)] added as the newest (moved to the front
    when already there), recorded at [now_s]. *)

val to_json : t -> Yojson.Safe.t
(** A JSON list of [{"seed", "advance", "recorded_at_s"}] objects. *)

val of_json : ctx:string -> Yojson.Safe.t -> (t, string) result
(** Decodes {!to_json}'s list; [ctx] names it in errors. *)
