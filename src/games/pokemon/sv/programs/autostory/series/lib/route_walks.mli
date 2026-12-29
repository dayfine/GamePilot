(** A checkpoint's walks along the routes it names, each led by what its route's
    file holds: its legs ({!Sv_walk_live.Live_leg_route}) or its places
    ({!Sv_walk_live.Live_place_route}). GamePilot's own. *)

type t
(** The routes of a checkpoint's walks, and what reads the way along them. *)

val make :
  picture:Wire.box ->
  reader:Sv_walk_live.Place_reader.t option ->
  routes:(string * Named_routes.route) list ->
  log:(string -> unit) ->
  t
(** Of a game shown in this box of the picture. [reader] is of the maps held,
    for the routes by places. *)

val listeners : t -> Sv_dodging.Frame_listener.t list
(** What is to hear of the checkpoint's races, for these walks. *)

val with_way :
  t ->
  delays:Sv_motion.Loop_delays.t ->
  route:string ->
  (Sv_dodging.Way_source.t ->
  estimate:Sv_place.Walk_estimate.t ref ->
  Sv_dodging.Way_source.stretch ->
  (unit, Engine_run.Failure.cause) result) ->
  (unit, Engine_run.Failure.cause) result
(** {!Sv_walk.Walk_and_talk_steps.game_steps}' step of this name. *)
