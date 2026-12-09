(** The plan's [game_settings] event (the fork's [options]): START, OPTION found
    by its name, then TEXT SPEED to FAST, BATTLE SCENE to OFF and BATTLE STYLE
    to SET, each value read before and after its RIGHT presses; B saves and
    closes the menu, then B until the overworld. Ported from the fork's
    [set_options] (AutoStory/PokemonFRLG_AutoStoryActions.cpp, [frlg/lean]) with
    its timings. Where it differs: the values are read by drawing each in the
    game's font ({!Frlg_text.Line_reading}) where the fork runs OCR, and no
    screenshots are kept. English only. *)

type item = {
  name : string;
  row : int;  (** From 0: the menu's row, as DOWN reaches it from the top. *)
  values : string list;  (** As RIGHT steps through them, wrapping. *)
  target : string;
}
(** An item of the OPTION menu and the value it is set to. *)

val targets : item list
(** TEXT SPEED, BATTLE SCENE, BATTLE STYLE, in row order. *)

val right_presses : string list -> current:string -> target:string -> int option
(** The fork's [option_right_presses]: RIGHT presses from [current] to [target]
    among the values, wrapping; [None] when either is not one. *)

val set :
  log:(string -> unit) -> unit -> (unit, Pokemon_engine.Failure.cause) result
(** From the overworld. Fails as [no_start_menu], [options_not_on_menu],
    [options_unread] (a value read as none of its item's), [options_not_set]
    (the value after the presses is not the target) or [not_closed]. *)
