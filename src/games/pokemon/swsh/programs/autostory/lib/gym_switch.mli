(** Sword and Shield: press a Gym mission switch, the pillar the player stands
    in front of (Hulbury's water switches). A press pans the camera to the
    waterfall it moves, and X does nothing during the pan; a missed press leaves
    control, so X opens the menu. The plate answers only within a few steps of
    one spot in front of it, so a missed press may step sideways and try again.
    New code, no fork counterpart. *)

type sweep = {
  heading_deg : float;
      (** Which way the first sideways step goes (90 = right); later steps
          alternate. *)
  step_ms : int;  (** How long each sideways step holds the stick. *)
  tries : int;  (** Presses in all, the first one included. *)
}
(** How a missed press steps sideways and tries again. *)

val no_sweep : sweep
(** One press, no step. *)

val sweep_of_args : Json_field.obj -> (sweep, string) result
(** The event's [sweep] object ([heading], [step_ms], [tries]), or {!no_sweep}
    when it is left out. *)

type game_steps = {
  mash : Mash_control.game_steps;
      (** The screen reads, presses and menu close of the press. *)
  tilt : float -> int -> (unit, Engine_run.Failure.cause) result;
      (** Hold the stick that way (degrees) that long (ms), then release. *)
}
(** What a switch press reads and does in the game. *)

val press :
  game_steps ->
  sweep ->
  timeout_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** A, then X once the pan has begun. When X opens the menu, closes it and,
    while tries are left, steps sideways and back up against the plate and tries
    again; [Error] (cause [switch_not_pressed]) after the last try. Once a pan
    has begun, waits for control to come back
    ({!Mash_control.mash_until_overworld}, B between X probes, so no A presses
    the switch again). *)
