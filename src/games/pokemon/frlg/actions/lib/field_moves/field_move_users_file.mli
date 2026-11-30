(** The field move users each console's save holds, kept on disk so a new
    [gamepilot run], a reset or a reload does not forget them: one JSON map,
    [field_move_users.json], beside {!Frlg_rng.Switch_rng_calibration}'s file in
    the local FRLG data directory ({!Repo_io.Repo_files.data_dir}
    [GAMEPILOT_FRLG_CONFIG "frlg"]), keyed by console ID, each value
    {!Field_move_users.to_text}'s text:
    {[
      {"version": 1, "consoles": {"console-b": "fly=3:pidgey,surf=2:"}}
    ]}
    GamePilot's own: the fork keeps the text in AutoStory's settings (its
    [FIELD_MOVE_USERS] option, PokemonFRLG_AutoStory.cpp). The run knows no save
    identity, so a console's text is its current save's; loading another save on
    that console costs only a party scan where a slot no longer lists the move.
*)

val default_path : unit -> string
(** [field_move_users.json] in the FRLG data directory. *)

val load_console :
  ?path:string -> console_id:string -> unit -> (string option, string) result
(** [console_id]'s text in the file at [path] (default {!default_path}); [None]
    when the file or the console's entry does not exist. *)

val save_console :
  ?path:string -> console_id:string -> string -> (unit, string) result
(** [console_id]'s text set in the file at [path], the other consoles' kept, its
    directory made if needed. *)
