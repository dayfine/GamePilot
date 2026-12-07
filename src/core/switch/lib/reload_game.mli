(** Reloading a Switch game from its last save in a single daemon session:
    closes the running game ({!Game_entry.close_game}), starts the game on
    [game_slot] ({!Game_entry.start_game}), waits for the game to boot to its
    title screen, presses A to continue from the save, and waits for the save to
    load. GamePilot's own helper built from {!Game_entry} and {!Switch_presses}.
*)

type timings = {
  boot_wait_ms : int;
      (** Milliseconds to wait after the launch's black screen for the title
          screen. *)
  title_wait_ms : int;
      (** Milliseconds to wait after pressing A at the title screen for the save
          to load. *)
}
(** Post-launch wait durations around the title-screen A press. *)

val default_timings : timings
(** Default reload timings: 25 000 ms for boot to title, 22 000 ms for save
    load. *)

val run :
  log:(string -> unit) ->
  picture:Wire.box ->
  game_slot:int ->
  ?timings:timings ->
  ?tile:Home_screen.tile_color ->
  unit ->
  (unit, string) result
(** Closes the running game, starts [game_slot] (1 the first HOME tile, 0 the
    cursor's; user slot 0), waits [timings.boot_wait_ms], presses A, waits
    [timings.title_wait_ms] (0 ms skipped), then fails if HOME, the user select
    or no signal still shows. The title screen is not told from the game. *)
