(** A run that fails with a shiny not saved yet is left for a person: a failed
    run goes back to the last save, which would lose it. *)

val guard :
  log:(string -> unit) ->
  mode:Frlg_actions.Rng_reset.mode ->
  Frlg_actions.Unsaved_shiny.t ->
  ('a, Pokemon_engine.Failure.t) result ->
  ('a, Pokemon_engine.Failure.t) result
(** The outcome; a failure with a shiny held is logged, handed over
    ({!Frlg_actions.Rng_reset.hand_over}) and becomes a
    {!Pokemon_engine.needs_takeover_code} at the same event. In the effect
    context. *)
