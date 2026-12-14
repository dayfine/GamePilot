(** The Day Care egg's blind presses after the save loads, and the egg's hatch.

    Ported from the held-step and egg-pickup presses of
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_BlindNavigation.cpp] and
    the egg's hatch ride in [PokemonFRLG_RngNavigation.cpp]. Where it differs:
    the fork tilts the left stick; this holds the D-pad, which walks the same.
    No fade watch on leaving the house, and no pond: the plan walks to the man.
*)

val held_presses : Frlg_rng.Rng_timings.t -> Wire.command list
(** The remaining in-game wait, then the step left whose step count rolls the
    egg at the held advance. *)

val leave_day_care : Wire.command list
(** Down held out of the Day Care house (the fork's walk out of a building,
    without its fade watch), then a wait for the fade-in and the door's step
    out, which the fork's pond walk does not need to wait for. *)

val close_after_repel : unit -> unit
(** After the Max Repel is picked in the bag: A through its message, then B back
    to the overworld (the fork's mashes after using a Max Repel). *)

val daycare_steps : log:(string -> unit) -> unit -> bool
(** In the Day Care house with a Max Repel just used: 254 steps, counted by the
    Repel's end and four more (the fork's Day Care step walk). [false] when its
    box never shows. *)

val pickup_presses : Frlg_rng.Rng_timings.t -> Wire.command list
(** The Start menu held open for the remaining in-game wait, closed, the Day
    Care man's five lines and the timed YES that takes the egg. *)

val pickup_mash_ms : int
(** 2500: B mashed after the YES to end the man's lines. *)

val hatch : log:(string -> unit) -> unit -> bool
(** On the overworld with the bike registered on Select: on the bike, then back
    and forth until the hatch's text box shows (45 minutes at most), and B
    mashed through the hatch and the nickname. [false] on the time limit. *)
