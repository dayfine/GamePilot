(** {!Held_crossing}'s steps on the console: a surfed leg held through the
    shared walker ({!Grid_walker.Leg_walker}), open and stopping at its first
    interrupt (a wild battle's flash or screen, fled; a trainer's text, read by
    {!Frlg_readers.Dialog}, their battle fought), the time from the hold's start
    to the text kept for the reckoning. A leg the walker can't hold (a turn, an
    action) fails as [route_unsupported]. GamePilot's own, as {!Held_crossing}.
*)

type config = {
  world : Frlg_steps.world;
  gait : Route_legs.gait;
  flee : unit -> (unit, Pokemon_engine.Failure.cause) result;
      (** Runs from a wild battle, back to the overworld. *)
  fight_trainer : unit -> (unit, Pokemon_engine.Failure.cause) result;
      (** Plays a trainer's battle from their text to the overworld. *)
  flash_delay_ms : int;  (** As {!Route_walk.t}'s. *)
  log : string -> unit;
}
(** What the steps walk with: {!Route_walk.t}'s. *)

val after_hold_watch_ms : int
(** 3500: after a whole hold, how long a trainer's text or a wild battle the
    last step set off is watched for (as {!Route_walk.after_wild_leg_watch_ms}).
*)

val make :
  config -> facing:Grid_geometry.Direction.t option -> Held_crossing.game_steps
(** The steps, from a player facing [facing]. *)
