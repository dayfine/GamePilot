(** Where {!Live_walk_and_talk}'s walks read the player on a map: the minimap
    matched against the map's reference ({!Sv_readers.Minimap_position}) near
    the last position, else over the whole map; the open map's window
    ({!Sv_readers.Map_position}); the N's angle when icons hide the radar's.
    Each map's reference is loaded once into [cache] from
    [src/games/pokemon/sv/assets/maps/<map>.pgm]. *)

type memory
(** Where a checkpoint's events last read the player on the minimap. *)

val memory : unit -> memory
(** An empty one, for one checkpoint. *)

val read_position_live :
  log:(string -> unit) ->
  picture:Wire.box ->
  memory:memory ->
  (string, Sv_readers.Minimap_position.reference) Hashtbl.t ->
  string option ref ->
  Sv_readers.Minimap_position.point option ref ->
  map:string ->
  last:Stick_walk.Map_leg.point option ->
  (Stick_walk.Map_leg.point option, Engine_run.Failure.cause) result
(** {!Sv_walk.Walk_and_talk_steps.game_steps}' [read_position]: the player on
    [map] on a fresh frame, searched near [last] (an event's first read: near
    [memory]'s, if on [map] and under 20 s old, and that position taken when the
    read fails); records [map] and the position found in the two refs. *)

val read_map_position_live :
  log:(string -> unit) ->
  picture:Wire.box ->
  (string, Sv_readers.Minimap_position.reference) Hashtbl.t ->
  map:string ->
  around:Sv_readers.Minimap_position.point * float ->
  Sv_readers.Minimap_position.match_result option
(** {!Sv_walk.Walk_and_talk_steps.game_steps}' [read_map_position]: the open
    map's window against [map]'s reference on a fresh frame. *)

val read_north_by_map_live :
  picture:Wire.box ->
  (string, Sv_readers.Minimap_position.reference) Hashtbl.t ->
  string option ref ->
  Sv_readers.Minimap_position.point option ref ->
  unit ->
  float option
(** {!Sv_walk.Walk_and_talk_steps.game_steps}' [read_north_by_map]: the radar's
    N, or the minimap matched against the last read's map near its last
    position. *)

val on_land_live :
  (string, Sv_readers.Minimap_position.reference) Hashtbl.t ->
  map:string ->
  Stick_walk.Map_leg.point ->
  bool option
(** {!Sv_walk.Walk_and_talk_steps.game_steps}' [on_land]:
    {!Sv_readers.Map_ground} on [map]'s reference; [None] when it does not load.
*)
