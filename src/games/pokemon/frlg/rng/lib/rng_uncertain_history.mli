(** The attempts whose miss matched more than one RNG state, kept until later
    attempts agree on which one was hit: a port of [RngUncertainHistory],
    [update_history], [all_equal] and [apply_seed_bump] from
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngCalibration.cpp]. Where
    it differs: a hit is voted on by its advance and its seed (the C++ votes on
    the advance alone), so no miss commits while its seed is in doubt; and an
    attempt with no hit near the winner is dropped, not committed. *)

type used = {
  boot_offset_ms : int;  (** The boot offset the attempt used, bump included. *)
  ingame_offset : int;  (** The in-game offset the attempt used. *)
  csf_offset : float;  (** The CSF offset the attempt used. *)
}
(** The offsets one attempt used: the C++'s [RngCalibrations]. *)

type attempt = {
  used : used;
  hits : Rng_miss_search.hit list;  (** Every state the search matched. *)
}
(** One attempt that matched more than one state. *)

type t
(** The uncertain attempts, oldest first (the C++'s [RngUncertainHistory]). *)

val empty : t
(** No uncertain attempt. *)

val attempts : t -> attempt list
(** Oldest first. *)

val length : t -> int
(** The number of uncertain attempts. *)

val default_max_advance_possibilities : int
(** [1], the C++'s default and every program's. *)

val default_advance_radius : int
(** [2] advances, the C++'s default and every non-egg program's. *)

val default_seed_radius_frames : int
(** [1] frame: how far apart two attempts' seeds may imply boot offsets and
    still agree (boot jitter); GamePilot's own, the C++ compares no seeds. *)

(** What one attempt's search tells ([update_history]'s effect). *)
type decision =
  | No_hits  (** Nothing matched; nothing changes. *)
  | Undetermined
      (** More than [max_advance_possibilities] states and not forced: refine
          the reading (Rare Candy) and decide again; the attempt is not kept. *)
  | Tie of t
      (** No single state repeats most: nothing is committed, and the attempt
          joins the uncertain ones ("More than 1 possible advances value hit.").
      *)
  | Commit of (used * Rng_miss_search.hit) list
      (** The hit nearest the winning state from each attempt that has one near
          it, this one included, oldest first; the uncertain attempts are
          cleared. *)

val all_equal : Rng_miss_search.hit list -> bool
(** Every hit the same seed and advance (fewer than two hits: [true]). *)

val update :
  ?max_advance_possibilities:int ->
  ?advance_radius:int ->
  ?frame_ms:float ->
  force_finish:bool ->
  t ->
  used ->
  Rng_miss_search.hit list ->
  decision
(** [update_history] for one attempt that used [used] and matched [hits]: one
    state commits; with more, each counts the attempts with a hit near it, and
    the highest count wins unless another equals it. *)

val seed_bump_frames : t -> int
(** [apply_seed_bump]: the frames the next attempt's seed moves while misses are
    uncertain, cycling [0, +1, -1, +2, -2], so it matches other states. *)
