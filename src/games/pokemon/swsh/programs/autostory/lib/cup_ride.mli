(** Sword and Shield: ride the Stow-on-Side Gym mission's teacup to its end by
    spinning ({!Cup_spin}) until the player has free overworld control. Green
    hands throw the cup around, so no fixed spin sequence lands it in the same
    place twice; the ride cycles through a pattern of spins and, after each,
    checks for control as {!Mash_control.control_free} does: X opens the main
    menu only once the player is out of the cup (in the cup X opens nothing),
    and B closes it again. New code, no fork counterpart. *)

type pair = { direction : Cup_spin.direction; rounds : int }
(** One entry of the pattern: which way to turn the stick and for how many full
    rounds. *)

type ride = {
  pattern : pair list;  (** cycled from the first pair; never empty *)
  right_lane : pair option;
      (** spun instead while the cup is in the course's right lane *)
  step_ms : int;  (** how long each stick position is held *)
  settle_ms : int;  (** the wait after each pair, before the control check *)
  timeout_ms : int;  (** how long the whole ride may take *)
}
(** One ride: the spin pattern and its timings. *)

type game_steps = {
  spin : Cup_spin.spin -> (unit, Engine_run.Failure.cause) result;
      (** Turns the stick for one spin and waits its settle time. *)
  control_free : unit -> (bool, Engine_run.Failure.cause) result;
      (** Whether X opens the main menu (then closed again). *)
  in_right_lane : unit -> bool;
      (** Whether the cup rolls in the course's right lane
          ({!Swsh_readers.Cup_lane}). *)
  now : unit -> float;  (** Current monotonic time in ms. *)
  log : string -> unit;
}
(** What the ride does in the game. *)

val action_name : string
(** ["ride_cup"]. *)

val timeout_code : string
(** The failure code when control is not free within [timeout_ms]:
    [cup_ride_timeout]. *)

val default_timeout_ms : int
(** 120000 ms. *)

val of_args : Json_field.obj -> (ride, string) result
(** A [ride_cup] event's args: [pattern], non-empty [[direction, rounds]] pairs;
    optional [right_lane] (one pair), [step_ms], [settle_ms] and [timeout_ms],
    defaulting to {!Cup_spin}'s step and settle and {!default_timeout_ms}. Bad
    args are [Error]. *)

val run : game_steps -> ride -> (unit, Engine_run.Failure.cause) result
(** Spins pair after pair, cycling the pattern, and checks for control after
    each; [Ok] at the first check that finds it, [cup_ride_timeout] once
    [timeout_ms] has passed with none. A spin or check error stops the ride. *)

val action :
  game_steps -> 'a -> Json_field.obj -> (unit, Engine_run.Failure.cause) result
(** The plan's game action: {!of_args}, then {!run}. *)
