(** The blind presses from the save in the Safari Zone's gate to a grass area,
    before Sweet Scent: up into the attendant's trigger, through the dialog (YES
    to 500 money, the 30 Safari Balls), the warp in, and the walk.

    Ported from [enter_safarizone] and
    [walk_to_safarizone{center,east,north, west}] in
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_BlindNavigation.cpp], with
    their holds and gaps. Where it differs: the fork tilts the left stick, this
    holds the D-pad (which walks the same, and which mGBA has too); English only
    (the Japanese dialog has one line more). The save stands one tile south of
    the gate's middle trigger tile (pokefirered
    [FuchsiaCity_SafariZone_Entrance]: triggers at (3..5, 3), so the save is at
    (4, 4)), facing up. *)

type leg = {
  button : Wire.button;  (** The D-pad direction, or [A] through a dialog. *)
  hold_ms : int;  (** How long it is held. *)
  release_ms : int;  (** The gap after it. *)
}
(** One press of the route. *)

val entrance : leg list
(** From the save to standing in the zone: the 600 ms walk up and the dialog's
    nine A presses, {!Frlg_rng.Safari_zone_route.entrance_ms} in all. *)

val walk : Frlg_rng.Safari_zone_route.area -> leg list
(** From the zone's entrance to the area's grass (North and West surf across the
    center pond first: A facing the water, YES to Surf and its line), lasting
    {!Frlg_rng.Safari_zone_route.walk_ms}. *)

val duration_ms : leg list -> int
(** The legs' holds and gaps added. *)

val presses : Frlg_rng.Safari_zone_route.area -> Wire.command list
(** {!entrance} then {!walk}, as presses. *)
