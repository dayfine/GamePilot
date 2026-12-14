(** The Day Care egg hatched on {!Daycare_step_route}'s lap: from the man (16,
    14) on the bike, east 2 to (18, 14), then the lap round and round, each leg
    raced against a box. The hatch's "Huh?" (white box) or nickname question
    (its blue box) ends the ride; another box (a sign) is cleared with B. Then B
    through the hatch and the question (NO). GamePilot's own: the fork's
    [hatch_daycare_egg] (PokemonFRLG_RngNavigation.cpp) rides left and right in
    place and stops at any box. *)

val man_to_lap : Daycare_step_route.leg
(** East 2, to a wall, from the man (16, 14) to the lap's start (18, 14). *)

val default_max_steps : int
(** 7000: past a Squirtle's 20 egg cycles of 256 steps (5120) and the cycle
    under way when the egg was taken. *)

val legs : max_steps:int -> Daycare_step_route.leg list
(** {!man_to_lap}, then whole laps (60 steps each) until [max_steps] or more. *)

val ride : log:(string -> unit) -> max_steps:int -> bool
(** From the man on the bike: {!legs} until the hatch's "Huh?" or nickname
    question shows, then the hatch mashed through, back on the overworld.
    [false] when no hatch came. *)
