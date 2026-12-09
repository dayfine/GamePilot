(** Sword and Shield: roll the Stow-on-Side Gym mission's spinning cup by
    turning the left stick round and round. Clockwise rolls the cup right,
    anticlockwise rolls it left. Each round is 12 stick positions 30 degrees
    apart, each held [step_ms], with no centred stick between them: the cup
    ignores a plain hold and separate stick taps that centre in between; about
    ten rounds free a stuck cup. The spin makes no control check first: the X
    menu does not open in the cup. New code, no fork counterpart. *)

(** Which way the stick turns, seen from above. *)
type direction =
  | Clockwise  (** north, east, south, west: rolls the cup right *)
  | Anticlockwise  (** north, west, south, east: rolls it left *)

type spin = {
  direction : direction;
  rounds : int;
  step_ms : int;  (** how long each of a round's 12 positions is held *)
  settle_ms : int;  (** the wait after the last position *)
}
(** One spin: which way, how many full turns, and how fast. *)

type game_steps = {
  submit : Wire.command list -> unit;
      (** Sends one batch, which the daemon runs back to back. *)
  log : string -> unit;
}
(** What the spin does in the game. *)

val action_name : string
(** ["spin_cup"]. *)

val default_step_ms : int
(** 60 ms per position: a round takes 720 ms. *)

val default_settle_ms : int
(** 2500 ms after the spin. *)

val steps_per_round : int
(** 12. *)

val headings : direction -> float list
(** One round's stick headings in degrees clockwise from north, from north: 0,
    30, ... 330 clockwise; 0, 330, ... 30 anticlockwise. *)

val commands : spin -> (Wire.command list, Engine_run.Failure.cause) result
(** Every round's left-stick presses, each held [step_ms] with no cooldown, then
    a [settle_ms] wait. *)

val direction_of_string : string -> direction option
(** ["clockwise"] or ["anticlockwise"]; [None] for any other name. *)

val int_or :
  where:string ->
  default:int ->
  least:int ->
  string ->
  Json_field.obj ->
  (int, string) result
(** The optional int field [name] of [args], [default] when absent; an error
    prefixed [where] when it is not an int or is below [least]. *)

val of_args : Json_field.obj -> (spin, string) result
(** A [spin_cup] event's args: [direction] ("clockwise" or "anticlockwise"),
    [rounds] (positive), optional [step_ms] (positive) and [settle_ms] (0 or
    more). *)

val run : game_steps -> spin -> (unit, Engine_run.Failure.cause) result
(** Submits {!commands} as one batch. *)

val action :
  game_steps -> 'a -> Json_field.obj -> (unit, Engine_run.Failure.cause) result
(** The plan's game action: {!of_args}, then {!run}. *)
