(** How many tiles a hold walked, read from the game screen before and after it:
    the map scrolls a tile (16 game pixels) for each tile walked, so the shift
    that lines the two shots up is the count. A step a wandering person blocked,
    which the walk would otherwise reckon as walked, shows as a shift one short.

    GamePilot's own: the fork walks by time and recovers from a lost walk
    afterwards (Overworld/PokemonFRLG_OverworldRecoveryWalk.cpp). *)

open Grid_geometry

val tiles_walked :
  before:Boulder_press.image ->
  after:Boulder_press.image ->
  Direction.t ->
  max_tiles:int ->
  int option
(** The tiles, 0 to [max_tiles], whose shift that way lines the shots up best,
    away from the player in the middle; [None] when no shift lines them up
    clearly (a screen with too little texture, or a fade between them). *)

val most_tiles : Direction.t -> int
(** The longest walk that way the shots can count: the shifted shots still share
    a third of the screen. *)

val shot : unit -> Boulder_press.image option
(** The screen now, once it stood still for two frames (or after half a second),
    with the gray-pixel probe subscribed only for it. *)

val rest_of : Grid_walker.Leg_spec.t -> walked:int -> Grid_walker.Leg_spec.t
(** The leg's tiles after the first [walked]: its held-up and slow steps counted
    from the new start. *)

val retry_gap_ms : int -> int
(** The wait before the [n]th hold again (from 1): longer each time, so a person
    who walks a beat does not stand in the way at every try. *)

val max_retries : int
(** 3: holds again before a leg still short fails the walk. *)

val before_hold :
  Frlg_steps.world ->
  Grid_maps.Connected_maps.place Grid_planning.Leg.t ->
  Grid_walker.Leg_spec.t ->
  Boulder_press.image option
(** The screen before a hold of [leg], when it is counted: a leg with no warp
    and no wall at its end that crosses a tile someone may wander onto. *)

val walk_rest :
  log:(string -> unit) ->
  hold:(Grid_walker.Leg_spec.t -> unit) ->
  Grid_walker.Leg_spec.t ->
  before:Boulder_press.image option ->
  (unit, Pokemon_engine.Failure.cause) result
(** After [spec] was held from the screen [before]: the tiles it walked, read
    from a new shot; when short, the rest held again ([hold]) after
    {!retry_gap_ms}, up to {!max_retries} times. [Ok] with no shot ([before]
    [None]: not counted) or no clear read, as the walk reckons. A leg still
    short fails with ["walk_blocked"]. *)
