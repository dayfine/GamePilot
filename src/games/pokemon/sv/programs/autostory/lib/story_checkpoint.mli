(** The SV AutoStory checkpoint runner. The opening action comes from
    PokemonSV_AutoStory_Segment_00.cpp. All input and reads use the current
    effect handler, including a scripted offline run. *)

val run :
  ?on_event:(int -> string Engine_run.Event_progress.t -> unit) ->
  log:(string -> unit) ->
  backend:Wire.backend ->
  l_stick_png:string ->
  Sv_engine.Plan.checkpoint ->
  (unit, Sv_engine.Failure.t) result
(** Run a decoded checkpoint with its game actions in plan order. *)
