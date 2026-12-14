(** The Day Care egg's blind presses after the save loads, and the egg's hatch.

    Ported from [trigger_held_daycare_egg_after_delay] and
    [collect_daycare_egg_after_delay] in
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_BlindNavigation.cpp] and
    [hatch_daycare_egg] in [PokemonFRLG_RngNavigation.cpp]. Where it differs:
    the fork tilts the left stick; this holds the D-pad, which walks the same.
    {!leave_day_care} has no fade watch, and there is no pond yet. The fork's
    [daycare_steps] pacing is {!Daycare_step_route} here. *)

val held_presses : Frlg_rng.Rng_timings.t -> Wire.command list
(** The remaining in-game wait, then Down pressed as the fork presses Left: from
    the prep's end (4, 6) facing north, the turn and the step onto the mat whose
    count rolls the egg at the held advance. *)

val leave_pokecenter : log:(string -> unit) -> unit -> bool
(** The fork's [leave_pokecenter] (PokemonFRLG_Navigation.cpp): Down held until
    the screen goes black, B and again on a miss, up to six tries, then 2.5 s.
    [false] when it never went black. *)

val leave_day_care : Wire.command list
(** Down held out of the Day Care house ([leave_pokecenter], without its fade
    watch), then a wait for the fade-in and the door's step out, which the
    fork's pond walk does not need to wait for. *)

val close_after_repel : unit -> unit
(** After the Max Repel is picked in the bag: A through its message, then B back
    to the overworld ([use_max_repel]'s mashes). *)

val pickup_presses : Frlg_rng.Rng_timings.t -> Wire.command list
(** The Start menu held open for the remaining in-game wait, closed, the Day
    Care man's five lines and the timed YES that takes the egg. *)

val untimed_pickup : log:(string -> unit) -> unit -> unit
(** The fork's [egg_pickup] (PokemonFRLG_RngNavigation.cpp), untimed, facing the
    man: B to clear a save's box, the man's five lines and the YES, then B
    through his last lines back to the overworld. Differs: fixed presses, not
    raced against the fork's dialog watchers. *)

val pickup_mash_ms : int
(** 2500: B mashed after the YES to end the man's lines. *)

val hatch : log:(string -> unit) -> unit -> bool
(** On the overworld with the bike registered on Select: on the bike, then back
    and forth until the hatch's text box shows (45 minutes at most), and B
    mashed through the hatch and the nickname. [false] on the time limit. *)
