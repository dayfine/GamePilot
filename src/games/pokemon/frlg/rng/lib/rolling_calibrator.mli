(** A Switch hunt's timing calibration across misses: the offset scores
    ({!Rng_offset_scores}), a 10-miss window and the fork's uncertain history.
    Port of the rolling history and [update_history] in
    [PokemonFRLG_RngCalibration.cpp]: a miss of several in-game offsets moves
    the aim only when one repeats across attempts. Differs: one Pokémon at
    several advances moves the boot offset at once; the next offsets are the
    scores' best, not the history's mean; offsets are compared as implied
    calibrations, not raw advances; saved misses carry over runs. *)

type sample = {
  implied_boot_offset_ms : float;
      (** Implied ideal [boot_offset_ms] for the state nearest the grid's best
          offset:
          [float_of_int used_boot_offset_ms -. float_of_int seed_delta_frames *.
           frame_duration_ms]. *)
  implied_ingame_offset : int;
      (** Its implied ideal [ingame_offset]:
          [used_ingame_offset - advance_delta]. *)
  candidates : (float * int) list;
      (** Every matched state's implied [(boot_offset_ms, ingame_offset)], this
          one included; [[]] stands for this one alone (a history saved before
          candidates were kept). *)
}
(** One miss in the window. *)

type estimate = {
  boot_offset_ms : int;
      (** The origin's boot offset moved by the grid's best frames. *)
  ingame_offset : int;
      (** The origin's in-game offset (CSF included) moved by the grid's best
          advances; after one Pokémon at several advances, the one the misses
          agree on, or the used one. *)
  csf_offset : float;  (** The next CSF offset in frames, from {!next_csf}. *)
  sample_count : int;  (** Misses in the window ([1..max_history]). *)
}
(** The offsets the next attempt aims with. *)

type t
(** The grid, its origin, and the window capped at [max_history] misses. *)

val max_history_length : int
(** Default window cap ([10]). *)

val min_parity_lock_samples : int
(** Minimum number of recent samples ([3]) required to declare a parity lock. *)

val default_frame_duration_ms : float
(** Frame duration in ms that converts [seed_delta_frames] to milliseconds
    ({!Rng_timings.switch}[.frame_duration_ms], [≈ 16.6667 ms]). *)

val advances_radius : int
(** [1024]: how far from the target advance a miss is searched, every miss (the
    fork's [get_advances_radius] halves it per miss). *)

val create : ?max_history:int -> ?frame_duration_ms:float -> unit -> t
(** An empty calibration with the window cap (at least [1]) and frame duration.
*)

val empty : t
(** Empty, with default settings. *)

val count : t -> int
(** Misses in the window. *)

val samples : t -> sample list
(** The window, newest first. *)

val scores : t -> Rng_offset_scores.t
(** The grid's misses, relative to the origin: the window's, so never more than
    [max_history]. *)

val uncertain_count : t -> int
(** Misses waiting in the uncertain history. *)

val saved_waiting : t -> int
(** Those of them {!carry} brought from earlier runs: already in the console's
    history. *)

val parity_locked : t -> bool
(** [true] when the target advance looks unreachable on a 2-advance-per-frame
    console: nothing hit it, and the last {!min_parity_lock_samples} samples
    missed by [±1] from offsets that bracket it. *)

val reset : t -> t
(** Clears the window, the advance observations, the grid, its origin and the
    uncertain history, while keeping the configuration. *)

val carry :
  t -> origin_boot_offset_ms:int -> origin_ingame_offset:int -> sample list -> t
(** [t] reset, its window holding [samples] (newest first) carried from earlier
    runs ({!Rng_miss_history}) and its grid their candidates, relative to the
    run's first offsets (the origin). A sample whose candidates imply several
    in-game offsets joins the uncertain history instead. *)

(** What one miss did to the calibration. *)
type recorded =
  | Nothing_matched  (** No hit: the calibration is unchanged. *)
  | Tied of t
      (** Several in-game offsets equally supported across the uncertain
          attempts (the fork's "More than 1 possible advances value hit."): the
          miss joins the uncertain history, the offsets stay. *)
  | Updated of { state : t; estimate : estimate; attempts : int }
      (** One offset won: [attempts] misses (the uncertain ones and this one)
          commit their state nearest it, and [estimate] is the scores' best. Or
          one Pokémon at several advances: this miss joins with all its states,
          and the in-game offset moves only if the misses agree on one. *)

val record :
  ?one_pokemon:bool ->
  t ->
  used_boot_offset_ms:int ->
  used_ingame_offset:int ->
  used_csf_offset:float ->
  hits:(int * int) list ->
  recorded
(** One miss's hits, each [(seed_delta_frames, advance_delta)]; the first miss
    sets the origin. The fork's rule above decides, or with [one_pokemon]
    ({!Rng_miss_refine.one_pokemon}; default [false]) and several advances,
    {!Rng_offset_scores.agreed_advances} the in-game offset. *)

val next_csf : used_csf_offset:float -> advance_delta:int -> float
(** The fork's CSF bump: a miss by one advance moves [used_csf_offset] half a
    frame against it ([-0.5] for [+1], [+0.5] for [-1]), remainder 2 frames
    (keeping its sign, as C's floating remainder); any other miss keeps it. *)

val exclusions_after_miss :
  excluded:(int * int) list ->
  target:int * int ->
  used_boot_offset_ms:int ->
  used_ingame_offset:int ->
  estimate option ->
  (int * int) list
(** The [(seed, advance)] targets the next attempt avoids: [excluded], plus the
    missed [target] when the miss left the offsets unchanged (or matched
    nothing): the same aim there tends to land on the same Pokémon again. *)
