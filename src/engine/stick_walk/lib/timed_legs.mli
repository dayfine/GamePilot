(** Plays timed stick legs in route order. *)

type game_steps = {
  before_leg : int -> Engine_rules.Stick_leg.t -> unit;
      (** Prepare the leg at this zero-based index, even for a zero ms hold. *)
  hold_direction :
    degrees:float -> int -> (unit, Engine_run.Failure.cause) result;
      (** Hold a direction for the requested number of milliseconds. *)
}
(** What the leg player does in the game. *)

val play :
  game_steps ->
  Engine_rules.Stick_leg.t list ->
  (unit, Engine_run.Failure.cause) result
(** Plays each leg. *)

val play_before_last :
  game_steps ->
  Engine_rules.Stick_leg.t list ->
  (unit, Engine_run.Failure.cause) result
(** Plays the preceding legs and prepares the last. *)

val hold :
  (Wire.command -> unit) ->
  ?run:Switch.Stick_tilt.run ->
  degrees:float ->
  int ->
  (unit, Engine_run.Failure.cause) result
(** Submits one stick hold with zero release time. *)
