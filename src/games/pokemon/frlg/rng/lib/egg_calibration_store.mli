(** The egg RNG's calibration histories as a console keeps them between runs,
    per egg target and side.

    GamePilot's own: the fork keeps its [EggCalibrationHistories]
    ({!Egg_calibration_histories}) in memory for one program run
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]), so a
    restarted run would start again from the UI's calibrations. Here each side
    (held, pickup) saves what its last attempt left, and the next run of that
    side on the same target starts from it. A side never reads the other's: the
    pickup aims at the plan's held frame, as without saved histories. *)

module H := Rng_calibration_history
module EH := Egg_calibration_histories

type side = {
  calibrations : H.calibrations;  (** What the next reset is timed with. *)
  wild_uncertain : H.uncertain;
  egg_uncertain : H.uncertain;
  wild : H.t;  (** The pond catches' seeds. *)
  history : H.t;  (** The side's own frame history: held or pickup. *)
}
(** One side's {!Egg_calibration_histories.t}, less the plan's initial
    calibrations and the other side's history. *)

type target = {
  held : H.state;
  pickup : H.state;
  compatibility : Egg_search.compatibility;
}
(** The egg aimed at, and the parents' compatibility: a hatched egg's held frame
    is read among the frames that make an egg at that compatibility, so a hit
    read at another one names the wrong frame. *)

type saved = {
  target : target;
  held_side : side option;
  pickup_side : side option;
}
(** What the sides learned on one target. *)

type t = saved list
(** Newest target first, at most {!max_targets}. *)

val max_targets : int
(** 4: older targets are dropped. *)

val side_of : EH.t -> EH.frame -> side
(** The side of the histories to save. *)

val restore : side -> EH.frame -> initial:H.calibrations -> EH.t
(** Histories from a saved side, [initial] the plan's calibrations and the other
    side's history empty. *)

val find : t -> target -> EH.frame -> side option
(** The side saved for [target], if any. *)

val with_side : t -> target -> EH.frame -> side -> t
(** [t] with that side of [target] set, [target] moved first. *)

val to_json : t -> Yojson.Safe.t
(** [[{"held": {"seed": 4660, "advance": 1000}, "pickup": {...},
     "compatibility": "low", "held_side": {"calibrations": {"seed_offset": 1.0,
     "csf_offset": 1.0, "ingame_offset": 0.0}, "wild": [...], "wild_uncertain":
     [...], "egg_uncertain": [...], "history": [...]}}]]: a history entry is
    [{"calibrations", "seed", "advance"}], an uncertain attempt
    [{"calibrations", "hits": [{"seed", "advance"}]}]. A side not saved is left
    out. *)

val of_json : where:string -> Yojson.Safe.t -> (t, string) result
(** Decodes {!to_json}'s array; [where] names the array in errors. A record with
    no ["compatibility"], from before it was kept, is left out: nothing says
    which one its hits were read at. *)
