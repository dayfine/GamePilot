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
(** 10600: past the slowest Day Care egg's 40 egg cycles of 256 steps (10240, a
    Dratini's) and the cycle under way when the egg was taken. *)

val legs : max_steps:int -> Daycare_step_route.leg list
(** {!man_to_lap}, then whole {!lap}s until [max_steps] or more. *)

val ride :
  log:(string -> unit) ->
  ?label:string ->
  ?on_steps:(int -> unit) ->
  max_steps:int ->
  unit ->
  bool
(** From the man on the bike: {!legs} until the hatch's "Huh?" or nickname
    question shows, then the hatch mashed through, back on the overworld.
    [false] when no hatch came. [on_steps]: the steps ridden, once a lap and at
    the hatch. [label] ("Egg hatch") starts each log line. *)
