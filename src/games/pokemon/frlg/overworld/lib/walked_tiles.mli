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

(** What the shots before and after a hold say of the leg. *)
type reading =
  | All  (** Its tiles were all walked. *)
  | Short of int  (** The tiles walked, fewer than the leg's. *)
  | Unclear
      (** A shot is missing or no shift is clear, or the count is {!most_tiles}
          on a longer leg, which says only that at least that many were walked.
      *)

val reading :
  Grid_walker.Leg_spec.t ->
  Boulder_press.image option ->
  Boulder_press.image option ->
  reading
(** The {!reading} of the leg's shots, before and after its hold. *)

val retry_gap_ms : int -> int
(** The wait before the [n]th hold again (from 1): longer each time, so a person
    who walks a beat does not stand in the way at every try. *)

val max_retries : int
(** 6: holds again before a leg still short fails the walk. *)

val counts : Grid_maps.Connected_maps.place Grid_planning.Leg.t -> bool
(** Whether a hold of the leg is counted from the screen: one with no warp. *)

val may_be_blocked :
  Frlg_steps.world -> Grid_maps.Connected_maps.place Grid_planning.Leg.t -> bool
(** Whether the leg crosses a tile someone may wander onto. *)

val before_hold :
  ?tiles:int ->
  Grid_maps.Connected_maps.place Grid_planning.Leg.t ->
  Boulder_press.image option
(** The screen before a hold of the leg, when it {!counts} and [tiles] (when
    given) matches the physical tile distance (a running ledge hop inflates
    [spec.tiles]). *)

(** What a count after a hold says. *)
type verdict =
  | Walked_all
      (** The leg's tiles, or no clear count and no battle seen late. *)
  | At_wall
      (** At the wall, the last hold all bumps: the walk goes on once the bump
          is over, or its turn would step a tile. *)
  | Hold_rest of int
      (** Short where someone may block a step, on a leg with wild battles (one
          {!measured} could not count), or short of a wall: the tiles walked,
          the rest held again. *)
  | Stopped_short of Pokemon_engine.Failure.cause
      (** [walk_short]: an open leg with no wild battles, which no one wanders
          onto, ended short; or [walk_uncounted]: an open leg after a battle
          seen late, with no clear count. *)

val verdict :
  may_be_blocked:bool ->
  wild:bool ->
  late_battle:bool ->
  holds:int ->
  Grid_walker.Leg_spec.t ->
  reading ->
  verdict
(** The verdict on a hold's {!reading}, the [holds]th of the leg; [late_battle]:
    a battle was seen only after the leg's hold. A hold again to a wall that
    moved nothing is at its end; where someone may stand in the way, only the
    last of {!max_retries} is. *)

type count
(** How far a leg got, counted from the last still shot on it. *)

val count_from : Boulder_press.image option -> count ref
(** No tile walked yet, from the shot before the leg ([None]: not counted). *)

val measured :
  count ref ->
  Grid_walker.Leg_spec.t ->
  Grid_trace.Leg_record.Interrupt.t ->
  int option
(** After a wild battle: the leg's tiles walked so far, read from a new shot,
    from which the rest is then counted. [None], with nothing changed, when the
    count is unclear and after anything else. *)

type held = {
  spec : Grid_walker.Leg_spec.t;  (** What was held. *)
  before : Boulder_press.image option;
      (** The screen before it; [None]: not counted. *)
  holds : int;  (** Holds so far, this one among them: from 1. *)
}
(** A hold whose tiles are not counted yet. *)

val held_from : count ref -> Grid_walker.Leg_spec.t -> held
(** The leg's first hold, to be counted from its last {!measured} tile. *)

val count_hold :
  log:(string -> unit) ->
  may_be_blocked:bool ->
  wild:bool ->
  late_battle:bool ->
  hold:(Grid_walker.Leg_spec.t -> unit) ->
  held ->
  (held option, Pokemon_engine.Failure.cause) result
(** The {!verdict} on a new shot. [Ok None]: all walked, or [At_wall] once the
    bump is over. On [Hold_rest] the rest is held again ([hold]) after
    {!retry_gap_ms} and returned, to be counted in turn; past {!max_retries},
    ["walk_blocked"]. *)

val walk_rest :
  log:(string -> unit) ->
  may_be_blocked:bool ->
  wild:bool ->
  late_battle:bool ->
  hold:(Grid_walker.Leg_spec.t -> unit) ->
  held ->
  (unit, Pokemon_engine.Failure.cause) result
(** {!count_hold} until the leg's tiles are all walked. *)
