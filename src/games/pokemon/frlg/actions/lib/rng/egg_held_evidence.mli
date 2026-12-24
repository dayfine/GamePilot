(** What the pickup's hatched eggs say about the save's held frame when 02 did
    not verify it: whether 03 is resetting from a save that cannot give the
    shiny. GamePilot's own: the fork
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]) hatches a
    test egg before its pickup phase.

    Every egg taken from one save has the save's held advance, so that one fits
    all of them, while the chance fits near it change from egg to egg. *)

module H := Frlg_rng.Rng_calibration_history

type t
(** The held frame aimed at, and the held advances each egg so far fits. *)

val start : held:H.state -> t
(** No eggs yet, on the frame 02 says it saved. *)

val warn :
  log:(string -> unit) -> H.state -> Frlg_rng.Egg_miss_search.hit list -> unit
(** Logs an egg whose pairs leave the held frame out: a hint, not a verdict. *)

val add :
  log:(string -> unit) ->
  Egg_calibration_refine.search ->
  Frlg_rng.Rng_miss_search.observation list ->
  t ->
  t
(** One more egg: its readings, Lv5 first then one per Rare Candy, searched over
    the held advances near the frame. The advances kept fit all of them. *)

val fits_held : t -> bool
(** Whether the newest egg fits the held frame aimed at. *)

val rule_out_aim : t -> t option
(** The newest egg fits the aim on a shiny pickup, yet it is plain: the save
    does not hold the aim. [None] when that egg fits no other held advance, so
    the save is not what is wrong. *)

val wrong_save_lead : int
(** 3: how many more eggs another held advance must explain, unless the aim is
    ruled out ({!rule_out_aim}). *)

val saved_elsewhere : t -> H.state option
(** The frame the save holds instead: the one other advance {!wrong_save_lead}
    eggs ahead of the aim, or, with the aim ruled out, the one that fits the
    most eggs. An egg that fits both or neither says nothing; level at the
    front, [None]. *)
