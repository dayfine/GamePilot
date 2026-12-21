(** A new game ({!New_game}) on the live console: its screen read on a frame
    newer than the inputs sent before it ({!Switch.Fresh_frame}), from the HOME
    menu ({!Switch.Home_screen}), the language list
    ({!Sv_readers.Language_list}), the look picker and ready screen
    ({!Sv_readers.New_game_screens}) and the name keyboard
    ({!Switch.Keyboard_typing}). The launch is {!Switch.Launch_by_title}'s, on
    the chosen game's tile by its art ({!Sv_readers.Home_tile}); its log counts
    HOME's tiles from 0. *)

type templates = {
  game : Sv_readers.Home_tile.game;  (** The game launched. *)
  label : string;  (** The language label's PNG bytes. *)
  home_art : string;  (** The game's HOME tile art PNG bytes. *)
}
(** The templates a run uploads. *)

val read_templates :
  game:Sv_actions.Game_choice.t ->
  Sv_actions.New_game_choices.t ->
  (templates, string) result
(** Read from the repo at the run boundary, before the console is claimed. *)

val run :
  picture:Wire.box ->
  log:(string -> unit) ->
  templates ->
  Sv_actions.New_game_choices.t ->
  (unit, Engine_run.Failure.cause) result
(** Uploads the templates and plays the new game with its probes subscribed. *)
