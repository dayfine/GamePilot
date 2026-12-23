(** After a commit in {!Egg_held_phase}: which held frame the save holds, from a
    test egg when one is hatched, else the target ([EggRng::held_frame_check],
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]). Differs: the
    fork confirms on the held history's newest entry, which an earlier run's
    saved hit fills when this egg's search finds nothing; here only this egg's
    own hits count, and a frame other than the target is named, not taken for
    it. *)

module H := Frlg_rng.Rng_calibration_history

val saved_frame :
  Egg_held_phase_types.target ->
  H.state list ->
  Egg_held_phase_types.saved_held option
(** One held frame the egg fits: that one, verified (the target's or not);
    several with the target among them: the target, unverified; else [None]. *)

val hatches_after : Egg_held_phase_types.target -> bool
(** Whether a commit is followed by a test egg: not after a plain [Save], unless
    the run reads an egg's IVs. *)

val unchecked :
  log:(string -> unit) ->
  Egg_held_phase_types.target ->
  Egg_held_phase_types.saved_held
(** The frame a plain [Save] holds: the target, not verified, logged. *)

val decide :
  log:(string -> unit) ->
  Egg_held_phase_types.target ->
  Egg_held_phase_types.state ->
  H.state list ->
  (Egg_held_phase_types.check * Egg_held_phase_types.state, string) result
(** {!Egg_held_phase_types.Locked_in} on {!saved_frame}, logged; none under a
    save is the fork's error (the frames the egg fits named), under [Log_only] a
    reset ({!Egg_held_phase_types.Missed_after_log}) with the held hit cleared.
*)
