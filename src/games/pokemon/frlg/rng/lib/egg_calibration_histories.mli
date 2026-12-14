(** The egg RNG's calibration histories: the wild catch's, the held frame's and
    the pickup frame's, and the calibrations the next reset is timed with.

    Port of [EggCalibrationHistories] ([PokemonFRLG_RngLoopRoutines.h]),
    [select_calibrations_for_frame], [confirm_held_frame_hit] and the
    [states_from_pairs] of [refine_egg_calibration]
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngLoopRoutines.cpp]).
    Differs: the histories are a value each function returns anew. *)

module H := Rng_calibration_history

type t = {
  initial : H.calibrations;  (** The plan's own: the fork's UI calibrations. *)
  calibrations : H.calibrations;  (** What the next reset is timed with. *)
  wild_uncertain : H.uncertain;
  egg_uncertain : H.uncertain;
  wild : H.t;  (** The pond catches' seeds. *)
  held : H.t;
  pickup : H.t;
}
(** [EggCalibrationHistories]. *)

(** Which egg frame a reset aims at. *)
type frame =
  | Held  (** The step that makes the egg. *)
  | Pickup  (** The talk that takes it. *)

val make : H.calibrations -> t
(** No history; [calibrations] both the initial and the current ones. *)

val frame : t -> frame -> H.t
(** The held or pickup history. *)

val with_frame : t -> frame -> H.t -> t
(** [t] with that frame's history replaced. *)

val clear_uncertain : t -> t
(** [clear_uncertain]: both uncertain histories emptied. *)

val advances_bump : times_not_held:int -> uncertain_attempts:int -> float
(** 0, -1, +1, -2, +2, ... as [times_not_held / 4 + uncertain_attempts / 2]
    counts 0, 1, 2, 3, 4, ...: the held frame's advance bump. *)

val select :
  log:(string -> unit) ->
  t ->
  seed_values:int list ->
  seed_position:int ->
  advances:int ->
  frame ->
  previously_hit_held_frame:bool ->
  times_not_held:int ->
  t
(** [select_calibrations_for_frame]: the frame's history's calibrations (CSF
    first on the held frame), the wild history's seed offset when it holds more
    hits, the seed bump on the pickup frame, and, on the held frame until it was
    hit, {!advances_bump} split into the CSF (modulo 2) and in-game offsets, on
    the last uncertain attempt's or the initial calibrations while the held
    history is empty. *)

val confirm_held_frame_hit :
  H.t ->
  H.uncertain ->
  locked_in:bool ->
  target_seed:int ->
  target_advance:int ->
  bool * H.t
(** [confirm_held_frame_hit]: after a save, whether the newest hit is the
    target; before it, with no uncertain attempt, whether any hit is, the
    history then pruned to those hits. *)

val states_from_pairs :
  take_first:bool -> (H.state * H.state) list -> H.state list
(** One side of each (held, pickup) pair, sorted and de-duplicated. *)
