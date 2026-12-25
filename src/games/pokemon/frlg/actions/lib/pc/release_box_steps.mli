(** [release_box] on the live screen: {!Release_box} over the PC's readers. New:
    the fork releases nothing. *)

val messages : string -> (Release_check.message * string) list
(** Each message as the box screen prints it for a Pokémon of this name
    (["WOOPER"]). *)

val make : log:(string -> unit) -> Release_check.game_steps
(** What {!Release_box.run} reads and does, on the game. *)

val handlers :
  log:(string -> unit) ->
  options:Run_options.t ->
  (string * Pokemon_engine.Game.game_action) list
(** [release_box], args as {!Release_box_args.decode} reads them. *)
