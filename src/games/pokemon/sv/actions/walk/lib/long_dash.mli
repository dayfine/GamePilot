(** Which moves of a ride's map walk dash: a route's [dash_from_px]
    ({!Sv_rules.Walk_args.route}). GamePilot's own; the fork's walks never dash,
    and its dash input is the Orthworm charge's
    (PokemonSV_AutoStory_Segment_24.cpp,
    {!Sv_actions.Story_input.dash_forward}). *)

val dash_long_moves :
  from_px:float ->
  ride:(stick_deg:float -> hold_ms:int -> int) ->
  dash:(stick_deg:float -> hold_ms:int -> int) ->
  log:(string -> unit) ->
  stick_deg:float ->
  hold_ms:int ->
  int
(** A ride's {!Map_walk.game_steps} [walk_forward] at [stick_deg] off the
    camera: a hold of [from_px] or more dashes at {!Map_walk.dash_physics}'
    speed, a shorter one rides. A cut dash returns ride ms for its distance. *)

val forward :
  float option ->
  by:Sv_rules.Walk_args.travel ->
  hold:(by:Sv_rules.Walk_args.travel -> stick_deg:float -> hold_ms:int -> int) ->
  log:(string -> unit) ->
  stick_deg:float ->
  hold_ms:int ->
  int
(** {!dash_long_moves} for [Some from_px], with [hold ~by] to ride and
    [hold ~by:Ride_dash] to dash; [hold ~by] alone for [None]. *)
