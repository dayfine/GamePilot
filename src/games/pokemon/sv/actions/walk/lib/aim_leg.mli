(** An aim waypoint's leg of a ride ({!Steered_route}): one straight hold at its
    pin with no minimap correction, for ground where the minimap misreads (a
    cave). On a confirm point the hold's end is read on the map and the pin
    aimed at again until the read is at the pin (within the point's stop
    radius); a hold that did not move the ride backs off first. Ours: the fork's
    walks are timed sticks with no map read. *)

type game_steps = {
  face : heading_deg:float -> (unit, Engine_run.Failure.cause) result;
      (** Turn the camera to a compass heading ({!Map_walk.face}). *)
  hold_forward : hold_ms:int -> int;
      (** Hold the left stick forward; the ms held before the overworld went. *)
  check_interrupt :
    unit -> (Sv_actions.Walk_interrupt.t, Engine_run.Failure.cause) result;
      (** What the screen shows after a hold. *)
  reads : Walk_reads.game_steps;
      (** The map check that reads where a hold got to, and the walk's log. *)
}
(** What an aim leg reads and does in the game. *)

type leg = {
  walk : string;  (** The walk's name, for a failure's text. *)
  point : Stick_walk.Map_leg.waypoint;  (** The aim point. *)
  prev : Stick_walk.Map_leg.point;
      (** The route's point before it: a stuck ride backs toward it. *)
  confirm : bool;  (** The point is a confirm one: its hold's end is read. *)
  last : bool;  (** The point ends the route: an unread confirm fails. *)
}
(** One aim point on its route. *)

(** How a leg's ride ended. *)
type outcome =
  | Arrived of Stick_walk.Map_leg.point
      (** At the point: the confirm's read, else the hold's reckoned end (no
          confirm, or a map that did not read). The next leg starts there. *)
  | Cut of {
      at : Stick_walk.Map_leg.point;  (** The cut hold's reckoned end. *)
      interrupt : Sv_actions.Walk_interrupt.t;  (** What the screen showed. *)
      tries : int;  (** The leg's tries so far. *)
    }  (** A hold ended early, or something showed after it. *)

val max_tries : int
(** Holds at a point again (16), after a miss or a wild battle, before the leg
    fails: a crowded cave interrupts more often than {!Map_walk.max_resumes}. *)

val hold_ms : Stick_walk.Move_physics.t -> px:float -> int
(** The hold, in ms, that covers [px] at the ride's speed. *)

val ride :
  game_steps ->
  Stick_walk.Move_physics.t ->
  leg ->
  from:Stick_walk.Map_leg.point ->
  tries:int ->
  (outcome, Engine_run.Failure.cause) result
(** Ride the leg from [from], with [tries] of {!max_tries} already spent.
    [aim_not_reached] when a confirm's read is still off the pin after them;
    [aim_end_unread] when the route's last confirm does not read on the map. *)

val after_hold :
  game_steps ->
  Stick_walk.Move_physics.t ->
  leg ->
  from:Stick_walk.Map_leg.point ->
  at:Stick_walk.Map_leg.point ->
  tries:int ->
  (outcome, Engine_run.Failure.cause) result
(** The leg after a hold held in full to [at], its reckoned end, with a clear
    screen: [Arrived at], or on a confirm point its read and further holds as
    {!ride}'s (one may be [Cut]). [from] is where the leg into the point started
    (after a run, the pin before it): the read is searched from there. *)

val after_battle :
  game_steps ->
  leg ->
  at:Stick_walk.Map_leg.point ->
  (Stick_walk.Map_leg.point, Engine_run.Failure.cause) result
(** Where a wild battle left the ride: the map read along the leg, else wide
    around [at], the cut hold's reckoned end, else [at] itself. *)
