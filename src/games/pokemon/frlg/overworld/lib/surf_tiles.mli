(** Where a surfing player may go, from pokefirered's src/field_player_avatar.c:
    a player on water is surfing, goes on over water, and steps off only onto
    land of elevation 3 ([CanStopSurfing]), which the game hops them onto. They
    surf as fast as they run ([PlayerNotOnBikeMoving]: "Same speed as running").

    GamePilot's own: the fork's walker does not cross water. *)

open Grid_maps
open Grid_geometry

val on_water : Map_data.t -> Tile_pos.t -> bool
(** Whether the tile is water: a player standing there is surfing. *)

val enters : surfing:bool -> Map_data.t -> Tile_pos.t -> on_foot:bool -> bool
(** Whether the player moves onto the tile, [on_foot] when a walk enters it:
    surfing, onto water, or onto such land whose elevation is 3 (any, on a map
    with no elevations); else as on foot. *)

val step_off_ms : int
(** 1000: after a hold that steps off the water, how long the hop onto land
    takes before the player takes input again. *)

val off_check_ms : int
(** 500: after {!step_off_ms}, how long Surf's mount may still show before the
    step off is taken not to have happened. *)

val wait_step_off : unit -> unit
(** Waits {!step_off_ms}, watching nothing. *)

val stepped_off : unit -> (unit, Pokemon_engine.Failure.cause) result
(** After a hold that should have stepped off the water: {!wait_step_off}, then
    whether the player is off Surf's mount ({!Frlg_readers.Surf_blob}), read for
    up to {!off_check_ms}. Fails as [still_surfing], at the leg that should have
    stepped off, before a walk planned on land goes on from the water. *)
