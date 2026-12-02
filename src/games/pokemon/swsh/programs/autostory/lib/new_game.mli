(** Launch a fresh Sword or Shield save from Switch HOME through language
    selection, look selection, Switch OS name entry, and final confirmation. *)

type screen = {
  home : bool;
  language_slot : int option;
  look_slot : int option;
  keyboard_cursor : Switch.Code_keyboard.key option;
  text_pixels : int;
  confirm_yes : bool;
}
(** Screen state observed during the SwSh new-game wizard. *)

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  launch : unit -> (unit, string) result;
  now : unit -> float;
  log : string -> unit;
}
(** Screen, controller, and HOME-launch callbacks for SwSh new game. *)

val run :
  game_steps ->
  language:string ->
  look:int ->
  name:string ->
  (unit, Engine_run.Failure.cause) result
(** [run steps ~language ~look ~name] launches the game from Switch HOME, picks
    [language] (default ["en"]), picks portrait [look] ([1..8]), types [name] on
    the Switch keyboard, and confirms [Yes] so Chairman Rose's opening cutscene
    begins. *)
