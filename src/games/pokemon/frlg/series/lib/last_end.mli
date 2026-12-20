(** Where the console's last save stands: the end pose of the last checkpoint
    that passed and saved on the console, kept in the states folder as
    [<console id>.last_end.json] (["console"] with no configured console). It
    carries the end from one [gamepilot run] to the next, as a series carries it
    from one checkpoint to the next. *)

val path : states:string -> console_id:string option -> string
(** The file the console's last end is kept in. *)

val load :
  states:string ->
  console_id:string option ->
  (Pokemon_engine.Pose.observed option, string) result
(** [Ok None] when no end was kept. *)

val write :
  states:string ->
  console_id:string option ->
  Pokemon_engine.Pose.observed ->
  (unit, string) result
(** Keeps the end, making the states folder when it is missing. *)
