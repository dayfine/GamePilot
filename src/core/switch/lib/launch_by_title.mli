(** Starting a game from HOME by its tile's title, on the live console: the
    fork's PLZA launch (PokemonLZA_AutoStoryLaunch.cpp), moved out of PLZA's
    autostory for the second game's new game. It closes the running game
    ({!Game_entry.close_game}), walks HOME's row to the game's tile by its title
    ({!Home_title.find_tile} with {!home_walk}, the title read on a
    {!Fresh_frame} after each press), and starts the game on that tile with the
    first user ({!Game_entry.start_game}). Where it differs from the fork: the
    title is matched to a template, not read by OCR, and the fork's log line
    naming the running game's tile before the close is not written. *)

val home_walk : Home_title.walk
(** HOME (160 ms, the fork's 960 ms settings-to-HOME delay) to the first tile,
    then Right (80 ms, 500 ms released) along the row, up to 8 tiles. *)

type game = {
  title : string;
      (** The game's name in the tile search's log and error:
          ["Pokémon Legends: Z-A"]. *)
  short_name : string;  (** The game in the launch's log line: ["PLZA"]. *)
  tile_color : Home_screen.tile_color;  (** Its tile's colour on HOME. *)
  title_shows : Effects.measurements -> bool;
      (** Its title shows over HOME's tile row on that frame. *)
}
(** The game launched. *)

val launch :
  log:(string -> unit) ->
  log_prefix:string ->
  picture:Wire.box ->
  game ->
  unit ->
  (unit, string) result
(** Close, find, start. Its own lines are logged as
    ["<log_prefix>: closing the running game, if any."] and
    ["<log_prefix>: launching <short_name>, HOME's tile <n>."] ([n] from 0); a
    tile not found is an error ending
    ["play it once so its tile moves to the front"]. *)
