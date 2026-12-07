(** Turns the player to face a minimap bearing by the minimap's arrow. Ported
    from the turn to a heading in PokemonLZA_AutoStoryWalks.cpp, with the facing
    read of PokemonLZA_BasicNavigation.cpp as its arrow read. Up to 4 turns
    until the arrow reads within 4 degrees, then an L tap; [heading_missed]
    after them, [arrow_unread] when no arrow shows in 40 s (as the fork's wait
    through a day and night change; the fork throws).

    Where it differs: the arrow is waited for by screen reads 100 ms apart, not
    by a watcher held 50 ms. *)

type game_steps = {
  submit : Wire.command -> unit;  (** Send one input and return once done. *)
  read_arrow : unit -> float option;
      (** Read the minimap's arrow on the latest frame. *)
  log_detail : string -> unit;  (** A line for the log alone. *)
}
(** What facing a bearing reads and does in the game. *)

val screen_game_steps :
  submit:(Wire.command -> unit) ->
  read_screen:(unit -> Walk_screen.t) ->
  log_detail:(string -> unit) ->
  game_steps
(** The steps, with the arrow read off a walk's screen read. *)

val face : game_steps -> float -> (unit, Engine_run.Failure.cause) result
(** [face steps heading]: the player faces [heading], or why not. *)

val turn_to : float -> float -> float
(** [turn_to now heading]: the turn from [now] to [heading], in (-180, 180]. *)
