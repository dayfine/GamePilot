(** 00.00-new-game's new game ({!New_game}) on the live console: its screen read
    on a frame newer than the inputs sent before it, from the HOME menu
    ({!Switch.Home_screen}), the language list ({!Sv_readers.Language_list}),
    the look picker and ready screen ({!Sv_readers.New_game_screens}) and the
    name keyboard ({!Switch.Keyboard_typing}). The launch closes the running
    game, walks HOME's row to Violet's tile by its title
    ({!Sv_readers.Violet_home_tile}, PLZA's walk: HOME 160 ms, 960 after; Right
    80 ms, 500 after; up to 8 tiles) and starts it with the first user
    ({!Switch.Game_entry}). *)

type templates = {
  label : string;  (** The language label's PNG bytes. *)
  home_title : string;  (** Violet's HOME title PNG bytes. *)
}
(** The templates a run uploads. *)

val read_templates : Sv_actions.New_game_choices.t -> (templates, string) result
(** Read from the repo at the run boundary, before the console is claimed. *)

val run :
  picture:Wire.box ->
  log:(string -> unit) ->
  templates ->
  Sv_actions.New_game_choices.t ->
  (unit, Engine_run.Failure.cause) result
(** Uploads the templates and plays the new game with its probes subscribed. *)
