(** A walk by a route's places on the console: {!Place_way} on the places
    {!Live_place_log} reads while the walk runs. GamePilot's own. *)

val with_way :
  picture:Wire.box ->
  place_log:Live_place_log.t option ->
  routes:(string * Place_way.route) list ->
  log:(string -> unit) ->
  route:string ->
  (Way_source.t ->
  Sv_rules.Walk_args.stick_move list ->
  (unit, Engine_run.Failure.cause) result) ->
  (unit, Engine_run.Failure.cause) result
(** {!Walk_and_talk_steps.game_steps}' step of this name, for these routes.
    Fails before any stick with no place log ([no_place_maps]) and for another
    route ([no_route]); and for a walk that ended well over 10 s of running from
    the route's last place ([talk_off_route]): the talk was another's. *)
