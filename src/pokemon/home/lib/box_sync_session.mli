(** One Pokémon HOME session on the console for {!Box_sync}: open HOME on the
    game, sync every range through the live box-screen steps ({!Box_pane},
    {!Home_bank.save}, {!Home_launch.open_game_from_menu}), and close HOME once
    at the end; with {!Box_sync.Keep_in_game}, after the deposit's save. *)

val run :
  log:(string -> unit) ->
  picture:Wire.box ->
  after_deposit:Box_sync.after_deposit ->
  Home_bank.templates ->
  Box_sync.config list ->
  (Box_observation.t list, string) result
(** From the Switch's HOME menu: open Pokémon HOME on the game, sync each range
    ({!Box_sync.run_ranges}, returning the boxes or not as [after_deposit]
    says), and close Pokémon HOME. What the run saw of each box it deposited. *)
