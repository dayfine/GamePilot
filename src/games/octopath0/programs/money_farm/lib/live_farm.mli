(** The money farm on the console: {!Money_farm.game_steps} over the ship's
    menu, the trips, the battle and the restart, each with its reader's probes
    subscribed only while it runs. *)

val game_steps :
  log:(string -> unit) ->
  picture:Wire.box ->
  tile:Switch.Home_screen.tile_color ->
  (Money_farm.game_steps, string) result
(** Uploads the readers' pictures and loads the walks; an error names a missing
    or broken file. *)
