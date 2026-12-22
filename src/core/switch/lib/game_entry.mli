(** Closing the game from HOME and starting one from a HOME tile: a port of the
    fork's NintendoSwitch_GameEntry.cpp (close_game_from_home,
    start_game_from_home_with_inference and move_to_user, the Pro Controller
    paths with video), its steps, waits, order and log lines.

    Differs, deliberately: a dimmed HOME counts as HOME; the close popup gets 2
    s to show after X; open-ended loops are bounded; the update menu and
    failed-to-connect are not read; a system error ({!System_error_dialog}) is
    closed and the launch retried 4 times; the console type is not read. *)

val close_game :
  log:(string -> unit) ->
  picture:Wire.box ->
  Home_screen.tile_color ->
  (unit, string) result
(** close_game_from_home: from HOME (pressing HOME until it shows), X to close
    the running game, A on the popup, until HOME shows again; "already closed"
    when two tries find no popup. *)

val start_game :
  log:(string -> unit) ->
  picture:Wire.box ->
  game_slot:int ->
  user_slot:int ->
  Home_screen.tile_color ->
  (unit, string) result
(** start_game_from_home_with_inference: from HOME, A on tile [game_slot] (from
    1; 0: the cursor's), then on user [user_slot] (0: the highlighted one),
    until the launch's black. A HOME press with a game running resumes it: close
    the game first. *)
