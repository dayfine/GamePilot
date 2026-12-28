(** The log of the places read beside a checkpoint's dodging walks
    ({!Sv_place.Place_log}): a line for each picture, and "no maps here" once
    where the ground has none. A walk that goes by the places has judged them,
    and the log says what it made of each. For another the log judges them
    itself, by the same rules ({!Sv_place.Place_belief}); the first is taken to
    start where the maps' axes do. No stick depends on it. *)

val beside :
  Place_reader.t option ->
  log:(string -> unit) ->
  (Sv_dodging.Frame_listener.t list -> 'a) ->
  'a
(** Runs the function with what is to hear of each race: the reader, then the
    log; nothing without a reader. The lines come after each race, in the
    pictures' order. The newest place waits for the walk's verdict, until the
    next race's end if need be; the last are logged when the function ends. *)
