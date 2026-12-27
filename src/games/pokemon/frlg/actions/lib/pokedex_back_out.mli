(** Out of the Pokédex after a step in it failed, from whichever of its screens
    the failure left up. New: the fork never reads the Pokédex. *)

val presses : int
(** The B presses: 8, for five screens and a few the game drops. *)

val press_ms : int
(** Between them: 1 s, a page's close. *)

val run : log:(string -> unit) -> (unit, Pokemon_engine.Failure.cause) result
(** B until every page is closed, then the overworld proved by opening the Start
    menu and closing it: a page with no reader looks like the overworld, but
    START opens nothing there. [Error] as [pokedex_not_closed]: the game may
    still be in the Pokédex, so walk nowhere. *)
