(** The blind presses from the save in the Safari Zone's gate to an area's grass
    before Sweet Scent: the attendant's dialog (the fork's [enter_safarizone],
    [PokemonFRLG_BlindNavigation.cpp]), then a walk planned on
    PokemonSimulation's Safari maps and held for its tiles, where the fork holds
    hand-measured times ([walk_to_safarizone*]). The save stays in the gate: the
    Safari Start menu has no SAVE. Each walk's time is fixed, and the RNG wait
    counts it ({!duration_ms}). *)

open Grid_geometry

type spot = { map : string; tile : Tile_pos.t; facing : Direction.t option }
(** A tile of a map, and the way to face there if it matters. *)

val arrival : spot
(** Where the warp in from the gate leaves the player: [SafariZone_Center] (26,
    30), facing north. *)

val pond_shore : spot
(** Where North and West start to Surf: [SafariZone_Center] (32, 19), facing the
    pond to the north. *)

val surf_water : spot
(** The pond's tile Surf puts the player on from {!pond_shore}: (32, 18). *)

val grass : Frlg_rng.Safari_zone_route.area -> spot
(** The area's grass tile the walk ends on, each the [safari_<area>_grass] place
    of the places table: Center (24, 27), East (30, 29), North (30, 32), West
    (15, 27), on [SafariZone_<Area>]. *)

type step = {
  label : string;  (** ["dialog A"], ["north 9"], ["surf A"]. *)
  commands : Wire.command list;
  ms : int;  (** How long the commands take: holds and gaps. *)
}
(** One press, or one planned leg with its turn tap. *)

type t = {
  area : Frlg_rng.Safari_zone_route.area;
  walk : step list;  (** From {!arrival} to {!grass}. *)
}
(** The presses to one area's grass. *)

val entrance : step list
(** From the save to standing in the zone: the 600 ms walk up and the dialog's
    nine A presses, {!Frlg_rng.Safari_zone_route.entrance_ms} in all. *)

val world : Grid_maps.Map_data.t list -> Frlg_overworld.Frlg_steps.world
(** The maps as one world, for {!plan}: no edge stalls (the zone's maps join by
    warps), and a step into tall grass costing a thousand tiles, since a wild
    battle on the way spoils the RNG target. *)

val plan :
  Frlg_overworld.Frlg_steps.world ->
  Frlg_rng.Safari_zone_route.area ->
  (t, string) result
(** The walk to the area's grass; an error when a map is missing or a leg cannot
    be held (an action leg other than the pond's Surf). *)

val load : Frlg_rng.Safari_zone_route.area -> (t, string) result
(** {!plan} on the Safari maps read from PokemonSimulation (once). *)

val walk_ms : t -> int
(** The walk's holds and gaps added. *)

val duration_ms : t -> int
(** {!Frlg_rng.Safari_zone_route.entrance_ms} plus {!walk_ms}: the share of the
    in-game wait the presses before Sweet Scent take. *)

val presses : t -> Wire.command list
(** {!entrance} then the walk, as presses. *)
