(** One Pokémon HOME session on the console for {!Box_sync}: open HOME on the
    game, sync every range through the live box-screen steps ({!Box_pane},
    {!Home_bank.save}, {!Home_launch.open_game_from_menu}), and close HOME once
    at the end. Moved from [Box_sync] unchanged but for taking a list of ranges.
*)

val run :
  log:(string -> unit) ->
  picture:Wire.box ->
  Home_bank.templates ->
  Box_sync.config list ->
  (unit, string) result
(** From the Switch's HOME menu: open Pokémon HOME on the game, sync each range
    ({!Box_sync.run_ranges}), and close Pokémon HOME. *)
