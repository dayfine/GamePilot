(** Empties one PC box by releasing every Pokémon in it, which only a save makes
    permanent: from the overworld facing a PC, over MOVE POKéMON. It walks every
    occupied slot with {!Release_check} before the first release, and checks
    each Pokémon again right before its own; the hand's place is known only by
    the presses made, so that second check is the one that counts. New: the fork
    releases nothing. The menus are pret pokefirered's [Task_ReleaseMon]
    (src/pokemon_storage_system_tasks.c). *)

val run :
  log:(string -> unit) ->
  Release_check.game_steps ->
  Release_box_args.t ->
  (unit, Pokemon_engine.Failure.cause) result
(** The box empty and the PC closed; a box empty already is left alone. A
    failure closes the PC, and its cause's code names what stopped it. Some of
    the box may be released by then, which is undone by loading the save. *)

val to_title :
  Release_check.game_steps -> int -> (unit, Pokemon_engine.Failure.cause) result
(** The hand from the box screen to the title, which must name this box; else
    [release_wrong_box]. *)

val occupied :
  Release_check.game_steps ->
  int ->
  (int list, Pokemon_engine.Failure.cause) result
(** With the hand on this box's title, its slots holding a Pokémon, in the
    walk's order; else [release_unread]. *)

val hand_onto :
  Release_check.game_steps ->
  box:int ->
  int ->
  (unit, Pokemon_engine.Failure.cause) result
(** The hand by way of this box's title to a position where a Pokémon shows;
    else {!to_title}'s cause or [release_hand_lost]. *)

val close : Release_check.game_steps -> unit
(** The PC closed, from its box screen or a summary. *)
