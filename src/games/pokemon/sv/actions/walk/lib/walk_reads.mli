(** A walk's position reads checked against where the player can be
    ({!Map_walk}): a read farther than a hold could reach is a misread and is
    read again, and checked on the map ({!Map_check}) when it comes back at the
    same spot (taken only if the map reads); a read far from where the hold
    should have taken the player is read again, then checked on the map; a first
    read far from the first waypoint is checked on the map, else read again near
    it; and a plan's start holds only once two reads agree by it. *)

type game_steps = {
  read_position :
    last:Stick_walk.Map_leg.point option ->
    (Stick_walk.Map_leg.point option, Engine_run.Failure.cause) result;
      (** Read the player's position on the route's map, searching near [last]
          first. *)
  read_on_map :
    around:Stick_walk.Map_leg.point * float ->
    (Stick_walk.Map_leg.point, Engine_run.Failure.cause) result;
      (** Open the map and read the player's position there within [radius] of
          [hint] ([~around:(hint, radius)], {!Map_check.read}). *)
  wait_ms : int -> unit;  (** Pause before reading again. *)
  log : string -> unit;  (** Log a progress line. *)
}
(** What a walk's reads read and do in the game. *)

val implausible_reads : int
(** Reads again after a misread before taking no position (3). *)

val retry_wait_ms : int
(** The pause before reading an unreadable minimap again (250 ms). *)

val agree_px : float
(** Two reads this close (10 px) are the same spot. *)

val agreed_read :
  game_steps ->
  last:Stick_walk.Map_leg.point option ->
  (Stick_walk.Map_leg.point option, Engine_run.Failure.cause) result
(** Reads near [last] until two reads in a row agree (within {!agree_px}),
    skipping unread ones, and takes the later; [None] after four reads with no
    such pair. What confirms an arrival on a dead-reckoned spot. *)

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
    [from] is read again, {!implausible_reads} times at most, then [None]; one
    that comes back within {!agree_px} is checked on the map, and is [None] if
    the map does not read. [overworld_failed] when the map does not close. *)

val read_near_map_checks : int
(** The most map checks {!read_near} or {!read_near_from} opens (1). *)

(** Where a read came from. *)
type source =
  | Minimap  (** a minimap read *)
  | Map_check  (** the map check's read of a repeated jump *)

val read_near_from :
  game_steps ->
  reach:float ->
  from:Stick_walk.Map_leg.point option ->
  hold_ms:int ->
  (Stick_walk.Map_leg.point option * source, Engine_run.Failure.cause) result
(** {!read_near}, with where its read came from: [Map_check] when a repeated
    jump was read on the map, so the caller does not check it on the map again.
*)

val budget_spent_code : string
(** ["map_check_budget"]: the walk has opened the map as often as it may
    ({!Map_check_budget.per_walk}). Like [overworld_failed], it stops the walk
    rather than fall back. *)

val stops_walk : string -> bool
(** Whether a map check failing with this code stops the walk: the map would not
    close ([overworld_failed]), or {!budget_spent_code}. *)

val map_check :
  game_steps ->
  around:Stick_walk.Map_leg.point * float ->
  fallback:string ->
  (Stick_walk.Map_leg.point option, Engine_run.Failure.cause) result
(** The map check's read of the player within [around] ([(hint, radius)]),
    logged; [Ok None], logged with [fallback], when it fails with the overworld
    back. [overworld_failed] when the map does not close, and
    {!budget_spent_code} when the walk may open it no more. *)

val map_check_between :
  game_steps ->
  Stick_walk.Map_leg.point ->
  Stick_walk.Map_leg.point ->
  fallback:string ->
  (Stick_walk.Map_leg.point option, Engine_run.Failure.cause) result
(** [map_check_between steps a b ~fallback]: the map check's read within reach
    of both [a] and [b]; [Ok None], logged with [fallback], when it fails with
    the overworld back. [overworld_failed] when the map does not close. *)

val start_read :
  game_steps ->
  Stick_walk.Map_leg.waypoint ->
  last:Stick_walk.Map_leg.point option ->
  (Stick_walk.Map_leg.point option, Engine_run.Failure.cause) result
(** A walk's first read with no plan start: one over 200 px from the first
    waypoint is checked on the map between it and the waypoint (a confident
    first read can be right); when the map does not read, the minimap is read
    again near the waypoint. [overworld_failed] when the map does not close. *)

val start_read_map_checks : int
(** The most map checks {!start_read} opens (1). *)

val start_at :
  ?unread:bool ->
  game_steps ->
  Stick_walk.Map_leg.point ->
  (Stick_walk.Map_leg.point option, Engine_run.Failure.cause) result
(** A walk's first read with a plan start: two agreeing reads ({!agreed_read})
    within 30 px of it, else one map check within 60 px of it read within 30 px,
    else [off_start] before it moves; [unread]: no read, the start itself,
    logged. Ours: the fork's WorldNavigation never reads a start. *)

val reckon_tolerance_px : hold_px:float -> float
(** How far (in map px) a read after a hold of [hold_px] may lie from the hold's
    dead-reckoned end ({!Dead_reckoning.reckon}): 0.35 of [hold_px], at least
    25. *)

val check_reckoned_map_checks : int
(** The most map checks {!check_reckoned} opens (1). *)

val check_reckoned :
  game_steps ->
  reach:float ->
  from:Stick_walk.Map_leg.point ->
  reckoned:Stick_walk.Map_leg.point ->
  hold_px:float ->
  Stick_walk.Map_leg.point ->
  (Stick_walk.Map_leg.point option, Engine_run.Failure.cause) result
(** The read [p] after a hold of [hold_px] from [from], checked against the
    hold's dead-reckoned end [reckoned]: [p], a read again near [reckoned], or
    the map check's within [reach] of it; [Ok None] when the map check fails.
    [overworld_failed] when the map does not close. *)
