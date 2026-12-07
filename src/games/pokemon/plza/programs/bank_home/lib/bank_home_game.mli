(** [pokemon_home.bank-plza]'s checkpoints as a game of the checkpoint engine
    ({!Plza_engine}): one action, [bank_in_home], opens Pokémon HOME on Legends:
    Z-A from the Switch's HOME menu, moves the gift catalog's Pokémon
    ({!Catalog_moves}) to their HOME boxes, saves HOME and closes it
    ({!Pokemon_home.Home_bank}); HOME's save banner is the end check, inside the
    action. Not in the fork, which banks nothing in Pokémon HOME. *)

type templates = {
  home : Pokemon_home.Home_bank.templates;
      (** What Pokémon HOME's steps find their way by. *)
  plza_title : string;
      (** PNG: "Legends: Z-A" over HOME's tile row, the cursor on its tile
          ({!Plza_readers.Switch_home_tile}). *)
}
(** The PNG templates a run uploads. *)

val action : string
(** ["bank_in_home"]: the one game action a plan names. *)

val check_plan : Plza_engine.Plan.t -> (unit, string) result
(** Before the console moves: every event is a {!action} with no args (its moves
    are the gift catalog's), and there is one at least. *)

val start_check :
  log:(string -> unit) -> templates -> (unit, Engine_run.Failure.cause) result
(** From anywhere, HOME and then Right along the Switch's HOME menu, up to 8
    tiles ({!Switch.Home_title.find_tile}), to Legends: Z-A's tile, the cursor
    left there; else [home_tile_not_found] (repeats). *)

val make :
  log:(string -> unit) ->
  picture:Wire.box ->
  moves:Catalog_moves.t ->
  templates ->
  Plza_engine.Game.t
(** The handlers of one run: {!action} only, which logs the expired gifts it
    skips and makes [moves] ({!Catalog_moves.of_catalog}). A walk, a scene, a
    talk, a save or a reload fails [no_handler]: Pokémon HOME saves inside the
    action, and a failed bank leaves HOME open for a look. *)
