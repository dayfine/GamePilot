(** Closes the game and continues from its autosave, on the ship. *)

type game_steps = {
  field : Octopath0_readers.Field_place.t Game_screen.game_steps;
      (** The places, read and pressed. *)
  close_game : unit -> (unit, string) result;  (** HOME, X, A. *)
  start_game : unit -> (unit, string) result;  (** The game's tile and user. *)
}
(** What the restart reads and does. *)

val live_game_steps :
  log:(string -> unit) ->
  picture:Wire.box ->
  tile:Switch.Home_screen.tile_color ->
  game_steps
(** The restart on the console, over {!Switch.Game_entry}: the tile the cursor
    is on after closing, and the highlighted user.
    {!Octopath0_readers.Field_place}'s probes must be subscribed. *)

val run : game_steps -> (unit, string) result
(** Closes and starts the game, then presses A through the title (繼續遊玩), the
    save list (its top slot, the autosave) and its question until the ship
    shows. *)
