(** Deleting one game's save data from System Settings (on a firmware whose Data
    Management lists Delete Save Data last): fixed presses, holds and waits, in
    two steps so that a person looks before anything is deleted. The screens are
    read by {!Delete_save_screen}, on the whole frame (the daemon's [native]
    viewport); a screen that is not there stops the steps with an error. *)

type game = { key : string; icon_png : string }
(** The game whose save is deleted: a short key and its icon on its "Delete Save
    Data for <user>" page as PNG bytes, in frame pixels. *)

val to_caution :
  log:(string -> unit) ->
  picture:Wire.box ->
  Home_screen.tile_color ->
  game ->
  (unit, string) result
(** Closes the running game and goes to [game]'s Caution screen in System
    Settings > Data Management > Delete Save Data, its red button selected.
    Deletes nothing. [Error] (nothing deleted) when the picture is not the whole
    frame, no row is the game, or a screen is not the one expected. *)

val confirm : log:(string -> unit) -> picture:Wire.box -> (unit, string) result
(** On the Caution screen with the red button selected ({!to_caution}'s end): A
    on it, OK on "Successfully deleted save data.", HOME. [Error] without a
    press when the red button is not showing selected, and after the one A when
    the success popup does not show. *)
