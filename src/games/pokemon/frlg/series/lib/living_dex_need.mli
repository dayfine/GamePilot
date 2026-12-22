(** Whether a save still needs a shiny of a species for its living dex, and the
    slot it would fill: what a hunt asks when it meets a shiny it was not aimed
    at. GamePilot's own. *)

val open_stage :
  Frlg_actions.Census_ledger.line list ->
  Dex_have.t ->
  Living_dex_file.t ->
  string ->
  string option
(** The species' own living-dex slot when it is empty, else the first empty one
    of its line's later stages (["also"]); [None] when the save has the line's
    wanted count, or no such slot is empty. *)

val of_console :
  ?dir:string -> string option -> string -> (string option, string) result
(** {!open_stage} by the files kept for this console's save, read when asked;
    [Error] without a console or when a file is missing or does not read. *)
