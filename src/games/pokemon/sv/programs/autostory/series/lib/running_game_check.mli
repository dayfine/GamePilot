(** The check, before a first attempt that does not follow a pass, that the
    console runs the run's game ([--options game]): {!Switch.Running_game} on
    HOME with both games' titles ({!Sv_readers.Home_tile}), so a refusal names
    the game that runs. Console A holds both (2026-12-05: a Violet run played
    Scarlet's save). *)

val read_titles :
  unit -> ((Sv_readers.Home_tile.game * string) list, string) result
(** Both games' HOME title PNG bytes, read from the repo before the console is
    claimed. *)

val check :
  game:Sv_actions.Game_choice.t ->
  home_titles:(Sv_readers.Home_tile.game * string) list ->
  log:(string -> unit) ->
  picture:Wire.box ->
  (unit, string) result
(** Uploads the titles, subscribes their probes, and runs
    {!Switch.Running_game.check} for ["Pokémon <game>"]; an error ends with the
    run's option (["(the run's game, --options game=violet)"]). *)
