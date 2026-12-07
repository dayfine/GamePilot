(** Live {!Screen_watch.game_steps} built on {!Effects}. *)

val make :
  ?first:Effects.measurements ->
  log:(string -> unit) ->
  ('state, 'sight, 'verdict) Watch_graph.t ->
  'sight Screen_watch.game_steps
(** Build {!Screen_watch.game_steps} that awaits frames via {!Effects.await} and
    submits inputs via {!Effects.submit}. When [first] is given, the first
    [read_sight] classifies it without awaiting a new frame. *)

val with_graph :
  ?first:Effects.measurements ->
  log:(string -> unit) ->
  ('state, 'sight, 'verdict) Watch_graph.t ->
  ('sight Screen_watch.game_steps -> 'a) ->
  'a
(** Subscribe to [graph.probes] for the duration of the callback and pass it
    [make ?first ~log graph]. *)
