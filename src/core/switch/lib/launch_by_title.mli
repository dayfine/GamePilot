(** Starting a game from HOME by its tile's title, on the live console: the
    fork's PLZA launch (PokemonLZA_AutoStoryLaunch.cpp). It closes the running
    game, walks HOME's row to the game's tile by its title, read on a
    {!Fresh_frame} after each press, and starts the game there with the first
    user. Where it differs from the fork: the title is matched to a template,
    not read by OCR, and the fork's log line naming the running game's tile
    before the close is not written. *)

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
(** Close, find, start, logging under [log_prefix]. A tile not found is an error
    that says to play the game once, so its tile moves to the front. *)
