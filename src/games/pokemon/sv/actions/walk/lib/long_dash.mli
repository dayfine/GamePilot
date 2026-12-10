(** Which moves of a ride's map walk dash: a route's [dash_from_px]
    ({!Sv_rules.Walk_args.route}). GamePilot's own; the fork's walks never dash,
    and its dash input is the Orthworm charge's
    (PokemonSV_AutoStory_Segment_24.cpp,
    {!Sv_actions.Story_input.dash_forward}). *)

val dash_long_moves :
  from_px:float ->
  ride:(hold_ms:int -> int) ->
  dash:(hold_ms:int -> int) ->
  log:(string -> unit) ->
  hold_ms:int ->
  int
(** A ride's {!Map_walk.game_steps} [walk_forward]: a hold that rides [from_px]
    or more is sent to [dash] for the same distance at {!Map_walk.dash_physics}'
    speed, a shorter one to [ride] as it is. The ms held, a cut dash's as the
    ride's ms for the distance it dashed ({!Timed_hold.hold_measured}). *)

val forward :
  float option ->
  by:Sv_rules.Walk_args.travel ->
  hold:(by:Sv_rules.Walk_args.travel -> hold_ms:int -> int) ->
  log:(string -> unit) ->
  hold_ms:int ->
  int
(** {!dash_long_moves} for [Some from_px], with [hold ~by] to ride and
    [hold ~by:Ride_dash] to dash; [hold ~by] alone for [None]. *)
