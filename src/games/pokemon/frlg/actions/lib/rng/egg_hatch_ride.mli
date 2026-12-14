(** The Day Care egg hatched on a lap off row 14 (the man steps down onto (16,
    14) when the parents make another egg): from the man on the bike to (28,
    15), then south 8 to the purple house and north 8 back, each leg raced
    against a box. The hatch's "Huh?" or nickname question ends the ride (B
    through both); another box (a sign) is cleared with B. GamePilot's own: the
    fork's [hatch_daycare_egg] (PokemonFRLG_RngNavigation.cpp) rides left and
    right in place and stops at any box. *)

val man_to_lap : Daycare_step_route.leg list
(** East 2, south 2, east 10, north 1, each to a wall: from the man (16, 14) to
    the lap's start (28, 15). 15 steps. *)

val lap : Daycare_step_route.leg list
(** South 8 to (28, 23), north 8 back to (28, 15), each to a wall: 16 steps. *)

val default_max_steps : int
(** 7000: past a Squirtle's 20 egg cycles of 256 steps (5120) and the cycle
    under way when the egg was taken. *)

val legs : max_steps:int -> Daycare_step_route.leg list
(** {!man_to_lap}, then whole {!lap}s until [max_steps] or more. *)

val ride : log:(string -> unit) -> max_steps:int -> bool
(** From the man on the bike: {!legs} until the hatch's "Huh?" or nickname
    question shows, then the hatch mashed through, back on the overworld.
    [false] when no hatch came. *)
