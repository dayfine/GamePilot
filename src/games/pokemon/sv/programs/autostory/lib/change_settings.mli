(** SV AutoStory's checkpoint 001: save, then set the game's options, as the
    fork's PokemonSV_AutoStory_Segment_01.cpp does. The save follows
    PokemonSV_SaveGame.cpp's tutorial save: X until the main menu, R, A at the
    Yes/No, B at the saved message, then B mashed 1600 ms. Options opens as
    PokemonSV_MenuNavigation.cpp opens a menu entry: X, the cursor to Options,
    A. The rows are set as PokemonSV_AutoStoryTools.cpp sets them: the 17 rows
    top to bottom, A, every prompt answered Yes and every message advanced until
    the main menu, B mashed 2000 ms. On a new save, Skip Cutscenes On brings a
    warning ("only after you have finished the main story once") and "Are you
    sure you want to skip cutscenes?" before "Your settings have been saved."
    (console A, 2026-11-30).

    The fork reads each row by OCR on its first attempt and presses blind on
    later ones; GamePilot reads the highlighted row's name and value by dark-ink
    templates ({!Sv_readers.Options_menu}) and presses Right until the value is
    read, stopping when the row or the value is not. The values are the fork's
    inference list; English only (the templates are English). *)

type screen = {
  main_menu : int option;  (** {!Sv_readers.Main_menu.cursor}. *)
  options : bool;  (** {!Sv_readers.Options_menu.shown}. *)
  on_row : bool;  (** {!Sv_readers.Options_menu.on_row} for the target. *)
  value_set : bool;  (** {!Sv_readers.Options_menu.value_set}. *)
  yes_no : Sv_readers.Yes_no.t;  (** {!Sv_readers.Yes_no.read}. *)
  dialog : Sv_readers.Dialog_box.t;  (** {!Sv_readers.Dialog_box.read}. *)
}
(** What the checkpoint reads on screen. *)

val nothing : screen
(** No screen read. *)

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  with_target :
    row:string ->
    value:string option ->
    (unit -> (unit, Engine_run.Failure.cause) result) ->
    (unit, Engine_run.Failure.cause) result;
      (** Runs the function with the Options row [row] (and [value]) searched,
          their template names as {!Sv_readers.Options_menu.row_template}'s. *)
  now : unit -> float;
  log : string -> unit;
}
(** What the checkpoint reads and does in the game. *)

(** One Options row, top to bottom. *)
type setting =
  | Set of { row : string; value : string }
      (** Set the row to the value (template names). *)
  | Pass of string  (** Leave the row (a volume) as it is. *)

val settings : setting list
(** The fork's 17 rows: text speed fast, skip move learning on, send to boxes
    automatic, give nicknames off, both camera controls regular, camera support
    off, interpolation normal, distance close, autosave off, show nicknames
    don't show, skip cutscenes on, the three volumes left, rumble on, helping
    functions off. *)

val run : game_steps -> (unit, Engine_run.Failure.cause) result
(** Save, open Options, set {!settings}, save them and back out to the
    overworld. Fails ([settings_failed]) when a menu, row, value or prompt is
    not read in time. *)
