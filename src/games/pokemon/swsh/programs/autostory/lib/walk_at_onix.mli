(** Sword and Shield: look for a wild Pokémon on screen and walk at it until its
    battle starts. The Onix by the Meetup Spot's fence wanders, so a fixed
    heading meets it only some of the time; this aims at where it stands now
    ({!Swsh_readers.Onix_finder}). The screen leaving the overworld on the way
    (the battle's white flash, fade or menu) ends the walk. New code, no fork
    counterpart. *)

type game_steps = {
  find : unit -> float option;
      (** Where the target stands, as a fraction of the screen's width. *)
  turn_camera :
    x:float -> hold_ms:int -> (unit, Engine_run.Failure.cause) result;
      (** Tilt the right stick sideways ([x] from -1 to 1) for [hold_ms]. *)
  walk_ahead : int -> (bool, Engine_run.Failure.cause) result;
      (** Hold the left stick straight up for that many ms, stopping early, with
          [true], if the screen leaves the overworld: the battle's white flash,
          after which its intro reads as neither fade nor menu. *)
  battle_started : unit -> bool;
      (** Whether the screen shows the battle's white fade or its menu. *)
  log : string -> unit;  (** Log progress lines. *)
}
(** What the walk reads and does in the game. *)

val camera_tap_ms : off_center:float -> int
(** How long a camera tap brings a target [off_center] (a fraction of the
    screen's width, signed) back to the middle: about 1.5 s of full tilt per
    screen width, measured on console B, clamped to 60 .. 400 ms. *)

val run : game_steps -> (unit, Engine_run.Failure.cause) result
(** Steps until the battle starts. Fails [target_not_seen] after a full turn of
    looking, or [target_not_reached] after 40 steps. *)
