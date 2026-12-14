(** What the egg RNG's held and pickup phases show in the watch page's Counters
    card ({!Watch_report.counters}): the step under way, the attempt, the frame
    aimed at, the last seed hit, the side's hits and the calibrations the reset
    is timed with. GamePilot's own: the fork's [EggRng] only logs these. *)

module H := Frlg_rng.Rng_calibration_history
module EH := Frlg_rng.Egg_calibration_histories

type progress = {
  phase : string;  (** The step under way: ["reset"], ["seed check"], ... *)
  attempt : int * int;  (** Resets so far (this one included), the limit. *)
  target : H.state;  (** The side's frame aimed at. *)
  last_seed : int option;  (** The seed the last seed ID found. *)
  hatch_steps : int option;  (** Steps ridden on the hatch lap so far. *)
}
(** Where a phase is. *)

val held :
  progress -> not_held:int -> hit:bool -> EH.t -> Wire.Watch.counter list
(** {!common} on the held history, then ["no egg in a row"] ([not_held]) and
    ["held frame hit"] (yes or no). *)

val pickup : progress -> held:H.state -> EH.t -> Wire.Watch.counter list
(** {!common} on the pickup history, then ["held frame"]: the saved one. *)

val common :
  side:string -> progress -> hits:H.t -> EH.t -> Wire.Watch.counter list
(** [phase], [attempt] ("3/99"), ["<side> target"] ("seed 5A0E adv 1000"),
    ["last seed"] ("target 5A0E" or "wrong 1111"), ["<side> hits"] ([hits]'s
    entries), the seed, CSF and in-game offsets, ["hatch steps"]. *)

val boot_offset : int -> Wire.Watch.counter
(** ["boot offset"] ("+120 ms"): the console's and the side's, fixed for a run.
*)
