(** A walk by a route's places on the console: {!Sv_dodging.Place_way} on the
    places {!Place_reader} reads while the walk runs, with {!Leg_log}.
    GamePilot's own. *)

val with_way :
  delays:Sv_motion.Loop_delays.t ->
  picture:Wire.box ->
  reader:Place_reader.t option ->
  legs:Leg_log.t ->
  routes:(string * Sv_rules.Goal_route.t) list ->
  log:(string -> unit) ->
  route:string ->
  (Sv_dodging.Way_source.t ->
  estimate:Sv_place.Walk_estimate.t ref ->
  Sv_dodging.Way_source.stretch ->
  (unit, Engine_run.Failure.cause) result) ->
  (unit, Engine_run.Failure.cause) result
(** {!Sv_walk.Walk_and_talk_steps.game_steps}' step of this name, for these
    routes. Fails before any stick without a reader ([no_place_maps]) and for
    another route ([no_route]); and for a walk that ended more than 10 s of
    running from the route's last place ([talk_off_route]). *)

val not_read : route:string -> (unit, Engine_run.Failure.cause) result
(** The failure [no_route], of a walk by a route the run does not have. *)
