(** [release_box] on the live screen: {!Release_box} over the PC's readers. New:
    the fork releases nothing. *)

val make : log:(string -> unit) -> Release_check.game_steps
(** What {!Release_box.run} reads and does, on the game. *)

val make_unnamed : log:(string -> unit) -> Release_check.game_steps
(** The same, for a caller that only shows Pokémon: a summary page tells it is
    up, its species and star unread, which saves drawing every species name.
    {!Release_box.run} must not have it: it could not tell what it releases. *)

val handlers :
  log:(string -> unit) ->
  options:Run_options.t ->
  (string * Pokemon_engine.Game.game_action) list
(** [release_box], args as {!Release_box_args.decode} reads them. *)
