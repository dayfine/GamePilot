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

val short_by :
  Grid_walker.Leg_spec.t ->
  Boulder_press.image option ->
  Boulder_press.image option ->
  int option
(** The tiles walked of the leg, read from the shots before and after its hold,
    when fewer than the leg's; [None] when it walked them all, when a shot is
    missing or the count unclear, and when the count is {!most_tiles} on a
    longer leg, which says only that at least that many were walked. *)

val retry_gap_ms : int -> int
(** The wait before the [n]th hold again (from 1): longer each time, so a person
    who walks a beat does not stand in the way at every try. *)

val max_retries : int
(** 3: holds again before a leg still short fails the walk. *)

val counts :
  Grid_maps.Connected_maps.place Grid_planning.Leg.t -> seen:bool -> bool
(** Whether a hold of the leg is counted from the screen: one with no warp,
    whose end no trainer's text follows ([seen]). *)

val may_be_blocked :
  Frlg_steps.world -> Grid_maps.Connected_maps.place Grid_planning.Leg.t -> bool
(** Whether the leg crosses a tile someone may wander onto. *)

val before_hold :
  Grid_maps.Connected_maps.place Grid_planning.Leg.t ->
  seen:bool ->
  Boulder_press.image option
(** The screen before a hold of the leg, when it {!counts}. *)

(** What a count after a hold says. *)
type verdict =
  | Walked_all  (** The leg's tiles, or no clear count. *)
  | Hold_rest of int
      (** Short where someone may block a step, on a leg with wild battles (one
          placed by a flash seen late), or short of a wall: the tiles walked,
          the rest held again. *)
  | Stopped_short of Pokemon_engine.Failure.cause
      (** [walk_short]: an open leg with no wild battles, which no one wanders
          onto, ended short. *)

val verdict :
  may_be_blocked:bool ->
  wild:bool ->
  held_again:bool ->
  Grid_walker.Leg_spec.t ->
  short:int option ->
  verdict
(** The verdict on a hold that walked [short] tiles, fewer than the leg's
    ([None]: all, or no clear count); a hold again to a wall that moved nothing
    is at its end. *)

val walk_rest :
  log:(string -> unit) ->
  may_be_blocked:bool ->
  wild:bool ->
  hold:(Grid_walker.Leg_spec.t -> unit) ->
  Grid_walker.Leg_spec.t ->
  before:Boulder_press.image option ->
  (unit, Pokemon_engine.Failure.cause) result
(** After [spec] was held from the screen [before] ([None]: not counted), the
    {!verdict} on a new shot: on [Hold_rest], the rest held again ([hold]) after
    {!retry_gap_ms}, up to {!max_retries} times, then ["walk_blocked"];
    [Stopped_short]'s cause otherwise. *)

val pieces : Grid_walker.Leg_spec.t -> Grid_walker.Leg_spec.t list
(** The leg in as few pieces as the shots can count, each at most {!most_tiles}
    that way and as even as they come, its held-up and slow steps with the piece
    they fall in, and its wall after the last: the leg alone when it is short
    enough. *)

val walk_in_pieces :
  log:(string -> unit) ->
  wild:bool ->
  walk:
    (Grid_walker.Leg_spec.t ->
    before:Boulder_press.image option ->
    (unit, Pokemon_engine.Failure.cause) result) ->
  Grid_walker.Leg_spec.t ->
  before:Boulder_press.image option ->
  (unit, Pokemon_engine.Failure.cause) result
(** [walk]s the leg from the screen [before] it: a leg with wild battles that is
    longer than the shots can count, and whose first shot was read, in its
    {!pieces}, each from a new shot, so a battle placed a tile off is found; any
    other leg whole. *)
