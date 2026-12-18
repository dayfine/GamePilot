(** The Safari Zone grass areas a Wild RNG target can be in, and how long the
    blind presses take from the save in the Fuchsia gate to that area's grass:
    the attendant's dialog (500 money for 30 Safari Balls and 600 steps, then
    the walk into the zone) and the walk to the area's nearest grass. Ported
    from [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_BlindNavigation.cpp]
    ([safari_zone_entrance_duration], [SAFARI_*_WALK_DURATION]) and the area
    choice by location in [PokemonFRLG_WildRng.cpp]. Where it differs: English
    only (the fork adds 1500 ms for the Japanese dialog), and the Safari Zone's
    surfing and fishing targets are not ported yet.

    The save sits in the gate, outside a Safari session: FireRed's Safari Start
    menu has no SAVE (pokefirered [start_menu.c], [SetUpStartMenu_SafariZone]),
    and Continue clears the Safari flag ([overworld.c],
    [Overworld_ResetStateOnContinue]). *)

(** A grass area, by the fork's target names. *)
type area =
  | Center  (** The entrance area's grass, west of the gate. *)
  | East  (** Area 1. *)
  | North  (** Area 2, past the center pond (the walk surfs across it). *)
  | West  (** Area 3, past the center pond (the walk surfs across it). *)

val all : area list
(** Every area, in the fork's order. *)

val of_location : string -> area option
(** The area of an encounter-table key ([safari_zone_entrance],
    [safari_zone_area_1_east], [safari_zone_area_2_north],
    [safari_zone_area_3_west]); [None] for any other place. *)

val is_safari_location : string -> bool
(** [location] is one of the Safari Zone's encounter-table keys. *)

val name : area -> string
(** ["center"], ["east"], ["north"] or ["west"]. *)

val entrance_ms : int
(** 20000: from the save in the gate to standing in the zone, the attendant's
    dialog and the warp in (English). *)

val walk_ms : area -> int
(** The walk from the zone's entrance to the area's grass, in ms: 2170, 17660,
    18910, 32930 (the fork's, which count the press gaps; West's counts 200 ms
    more than its presses add up to, kept as the fork has it). *)

val route_ms : area -> int
(** {!entrance_ms} plus {!walk_ms}: the share of the in-game wait the presses
    before Sweet Scent take. *)
