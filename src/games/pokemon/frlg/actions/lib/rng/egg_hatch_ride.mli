(** The Day Care egg hatched on a lap off row 14 (the man steps down onto (16,
    14) when the parents make another egg): from the man on the bike to (28,
    16), then west 19 and east 19 along row 16, wall to wall, each leg raced
    against a box. The hatch's "Huh?" or nickname question ends the ride (B
    through both); another box (a sign) is cleared with B. GamePilot's own: the
    fork's [hatch_daycare_egg] (PokemonFRLG_RngNavigation.cpp) rides left and
    right in place and stops at any box. *)

val man_to_lap : Daycare_step_route.leg list
(** South 2, east 12, each to a wall: from the man (16, 14) to the lap's start
    (28, 16). 14 steps. *)

val lap : Daycare_step_route.leg list
(** West 19 to (9, 16), east 19 back to (28, 16), each to a wall: 38 steps. *)

val default_max_steps : int
(** 7000: past a Squirtle's 20 egg cycles of 256 steps (5120) and the cycle
    under way when the egg was taken. *)

type course = {
  to_lap : Daycare_step_route.leg list;  (** From the start to the lap. *)
  lap : Daycare_step_route.leg list;  (** Ridden round until the hatch. *)
}
(** Where an egg is hatched: the legs to a lap, then the lap. *)

val daycare : course
(** {!man_to_lap}, then {!lap}: the Day Care's. *)

val water_labyrinth : course
(** From below the Water Labyrinth's gentleman (14, 12): south 1 and east 3 to
    (17, 13), then row 13 west 6 to (11, 13) and east 6 back, each to the water:
    the Togepi egg's ({!Gift_dialog.Egg_gentleman}). *)

val water_labyrinth_max_steps : int
(** 3500: past a Togepi's 10 egg cycles of 255 steps (2550) and the cycle under
    way when the egg was given. *)

val legs :
  ?course:course -> max_steps:int -> unit -> Daycare_step_route.leg list
(** [course]'s (default {!daycare}) legs to its lap, then whole laps until
    [max_steps] or more. *)

val ride :
  log:(string -> unit) ->
  ?on_steps:(int -> unit) ->
  ?course:course ->
  max_steps:int ->
  unit ->
  bool
(** From [course]'s start (default the Day Care man's) on the bike: {!legs}
    until the hatch's "Huh?" or nickname question shows, then the hatch mashed
    through, back on the overworld. [false] when no hatch came. [on_steps]: the
    steps ridden, once a lap and at the hatch. *)
