(** From the Switch's HOME menu to Pokémon HOME's boxes with a game connected:
    close any running game (HOME cannot connect to a game that runs), find and
    start Pokémon HOME's tile ({!Home_tile}) with the first user, pass its title
    to the main menu ({!Home_menus.main_menu}), and connect the game whose icon
    its game list shows, until the box screen shows ({!Box_view.shown}). *)

val open_game_from_menu : log:(string -> unit) -> (unit, string) result
(** From Pokémon HOME's main menu, with {!Box_view.probes} and
    {!Home_menus.probes} already subscribed: opens the game list, selects the
    game's tile, connects, and waits for {!Box_view.shown}. *)

val to_boxes :
  log:(string -> unit) ->
  picture:Wire.box ->
  home_art:string ->
  home_title:string ->
  game_icon:Effects.template_hash ->
  (unit, string) result
(** [home_art] and [home_title] are the PNGs of Pokémon HOME's tile art and
    title ({!Home_tile}); the boxes' probes must be subscribed. *)
