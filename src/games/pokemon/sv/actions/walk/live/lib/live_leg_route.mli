(** A walk by a route's legs on the console: {!Sv_dodging.Leg_way} on what
    {!Way_ahead} reads while the walk runs. Nothing measures where the player
    is. GamePilot's own. *)

type t
(** The routes of a checkpoint's walks, and the walk that runs. *)

val make :
  picture:Wire.box ->
  readers:(module Landmark_reader.S) list ->
  routes:(string * Sv_rules.Route_legs.t) list ->
  log:(string -> unit) ->
  t
(** Of a game shown in this box of the picture, these readers its landmarks'. *)

val listener : t -> Sv_dodging.Frame_listener.t
(** What is to hear of the checkpoint's races. Each race of a walk by legs is
    logged as it begins: the leg, where it leads, and the last picture read. *)

val with_way :
  t ->
  delays:Sv_motion.Loop_delays.t ->
  route:string ->
  (Sv_dodging.Way_source.t ->
  estimate:Sv_place.Walk_estimate.t ref ->
  Sv_dodging.Way_source.stretch ->
  (unit, Engine_run.Failure.cause) result) ->
  (unit, Engine_run.Failure.cause) result
(** {!Sv_walk.Walk_and_talk_steps.game_steps}' step of this name, for these
    routes. Fails before any stick for another route ([no_route]), and for one
    that {!Way_ahead.make} refuses ([bad_route]). Fails too for a walk that a
    talk ended before its last leg ([talk_off_route]). *)
