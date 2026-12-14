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
  last_advance : int option;
      (** The advance the egg search after that seed's hatch found; [None]
          before it, or when several advances fit. *)
  seed_window : int list * int;
      (** The seed table's seeds around the target and the target's index: the
          side's [seed_values] and [seed_position]. *)
  hatch_steps : int option;  (** Steps ridden on the hatch lap so far. *)
}
(** Where a phase is. *)

val held :
  progress -> not_held:int -> hit:bool -> EH.t -> Wire.Watch.counter list
(** {!common} on the held history, then ["no egg in a row"] ([not_held]) and
    ["held frame hit"] (yes or no). *)

val pickup : progress -> held:H.state -> EH.t -> Wire.Watch.counter list
(** {!common} on the pickup history, then ["held frame"]: the saved one. *)

val off_by :
  seed_window:int list * int ->
  target:H.state ->
  last_seed:int option ->
  last_advance:int option ->
  string
(** The last identified hit's seed rows and advances from the target:
    ["seed 0, adv +3"], ["seed -1 (EDDE), adv ?"], ["seed ? (1111), adv -2"]
    (outside the window). ["seed 0, adv 0"] is a hit; ["?"]: unknown. *)

val found_advance : H.state list -> int option
(** An egg search's advance for {!progress.last_advance}: the hits' one advance,
    [None] with none or several. *)

val common :
  side:string -> progress -> hits:H.t -> EH.t -> Wire.Watch.counter list
(** [phase], ["<side> off by"] ({!off_by}: [0, 0] is a hit), [attempt] ("3/99"),
    ["<side> target"] ("seed 5A0E adv 1000"), ["last seed"] ("target 5A0E" or
    "wrong 1111"), ["<side> hits"] ([hits]'s entries), the seed, CSF and in-game
    offsets, ["hatch steps"]. *)

val boot_offset : int -> Wire.Watch.counter
(** ["boot offset"] ("+120 ms"): the console's and the side's, fixed for a run.
*)
