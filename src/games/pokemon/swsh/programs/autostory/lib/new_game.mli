(** Launch a fresh Sword or Shield save from Switch HOME through language
    selection, look selection, Switch OS name entry, and final confirmation. *)

type screen = {
  home : bool;  (** Switch HOME menu is lit on screen. *)
  language_slot : int option;
      (** Highlighted language slot ([0..9], column-major) when shown. *)
  look_slot : int option;
      (** Highlighted appearance portrait ([1..8], row-major) when shown. *)
  keyboard_cursor : Switch.Code_keyboard.key option;
      (** Key under the Switch OS keyboard cursor when shown. *)
  text_pixels : int;
      (** White pixel count in the Switch keyboard text field. *)
  confirm_yes : bool;
      (** Final confirmation screen is shown with [Yes] highlighted. *)
}
(** Screen state observed during the SwSh new-game wizard. *)

type game_steps = {
  read_screen : unit -> screen;  (** Read the current new-game screen state. *)
  submit : Wire.command list -> unit;  (** Send controller commands. *)
  launch : unit -> (unit, string) result;
      (** Launch the game from Switch HOME. *)
  now : unit -> float;  (** Current wall-clock time in milliseconds. *)
  log : string -> unit;  (** Emit a log line for the run. *)
}
(** Screen reads, controller inputs, and HOME launch for SwSh new game. *)

val run :
  game_steps ->
  Swsh_actions.New_game_choices.t ->
  (unit, Engine_run.Failure.cause) result
(** [run steps choices] validates [choices], launches the game from Switch HOME,
    picks [choices.language], picks portrait [choices.look] ([1..8]), types
    [choices.name] on the Switch keyboard, and confirms [Yes] so Chairman Rose's
    opening cutscene begins. *)
