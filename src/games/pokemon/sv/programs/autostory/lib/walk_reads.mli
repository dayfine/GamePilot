(** A walk's position reads checked against where the player can be
    ({!Map_walk}): a read farther than a hold could reach is a misread and is
    read again, unless it comes back at the same spot, and a first read far from
    the plan's start or first waypoint gives way to them. *)

type game_steps = {
  read_position :
    last:Stick_walk.Map_leg.point option ->
    (Stick_walk.Map_leg.point option, Engine_run.Failure.cause) result;
      (** Read the player's position on the route's map, searching near [last]
          first. *)
  wait_ms : int -> unit;  (** Pause before reading again. *)
  log : string -> unit;  (** Log a progress line. *)
}
(** What a walk's reads read and do in the game. *)

val implausible_reads : int
(** Reads again after a misread before taking no position (3). *)

val agree_px : float
(** Two reads this close (10 px) are the same spot. *)

val distance : Stick_walk.Map_leg.point -> Stick_walk.Map_leg.point -> float
(** Straight-line distance in map pixels. *)

val point_text : Stick_walk.Map_leg.point option -> string
(** ["(x, y)"], or ["none"]. *)

val read_near :
  game_steps ->
  reach:float ->
  from:Stick_walk.Map_leg.point option ->
  hold_ms:int ->
  (Stick_walk.Map_leg.point option, Engine_run.Failure.cause) result
(** The read after a hold of [hold_ms] from [from]. A read over [reach] from
    [from] is a misread and is read again, {!implausible_reads} times at most,
    then [None]; a misread that comes back within {!agree_px} of the one before
    is where the player is. 02.23's Violet run (console A, 2026-12-06) read
    (418, 770) and (423, 770) after a boulder had knocked the player back down
    Bombirdier's trail, called both misreads, and rode the valley's eight
    waypoints on estimates. *)

val start_read :
  game_steps ->
  Stick_walk.Map_leg.waypoint ->
  last:Stick_walk.Map_leg.point option ->
  (Stick_walk.Map_leg.point option, Engine_run.Failure.cause) result
(** A walk's first read with no plan start: one over 200 px from the first
    waypoint is a misread and is read again near the waypoint (02.21,
    2026-12-06: (1937, 496) at Area One Central planned a 104 s hold). *)

val start_at :
  game_steps ->
  Stick_walk.Map_leg.point ->
  (Stick_walk.Map_leg.point option, Engine_run.Failure.cause) result
(** A walk's first read with a plan start: the start wins over a read more than
    30 px from it (02.21, 2026-12-06: icons at Area One Central's Pokémon Center
    made the first read (539, 892), 67 px off). The read after the first hold
    corrects a wrong start through {!read_near}. *)
