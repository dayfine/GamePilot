(** Wild Zone 1 on the full map: its outline, the way out by its far gate, and
    the check that the player is out. Ported from
    PokemonLZA_AutoStoryZone1.h/.cpp.

    Where it differs: the routes to the zone's catch spots (the fork's road
    entry, 100 spot and 80 spot) are the plans' data, 03.10's and 03.11's
    [catch_in_zone] routes ({!Engine_plan_format.Waypoint_route_decode}); the
    way out by the far gate stays here, as it is chosen from the pin read. *)

val rocks : Map_leg.waypoint
(** Taunie's rocks (476, 224), where 03.10 starts. *)

val rocks_radius : float
(** 8: how far from {!rocks} a pin still reads as on them, as the fork's catch
    checks its start (PokemonLZA_AutoStoryCatches.cpp). *)

val near_rocks : Map_leg.point -> bool
(** The pin within {!rocks_radius} of {!rocks}. *)

val pin_in_zone : Map_leg.point -> bool
(** Inside the zone's outline (traced from map frames, every pin read in the
    zone so far inside it; even-odd rule), and not at the map's centre: out of
    every wild zone the map opens on the player at its centre, (401, 224) within
    3 (on the street outside the far gate the pin read (401, 223) to (401, 225);
    tight, so Weedle caught at (402, 230) stays in). *)

val exit_legs : Map_leg.point -> Map_leg.point list
(** The points from [start] to the far gate (361, 252), between its pillars,
    where "A Leave" shows: the gate alone when [start] is east of it on its line
    (bearing 270 within 8: a run 20 off it ended on a pillar, 2026-11-17), else
    the run-up (375, 252) first. *)

val point_text : Map_leg.point -> string
(** "(401, 224)". *)

val check_out :
  (unit -> Map_leg.point option) -> (string, Engine_run.Failure.cause) result
(** Reads the pin up to twice, stopping at the map's centre: [Ok] with the reads
    when none is in the zone; [in_wild_zone] on one in it; [zone_unread] on no
    pin. The plan's [check_out_of_zone_1], as PokemonLZA_AutoStoryZone1.cpp
    checks it. *)
