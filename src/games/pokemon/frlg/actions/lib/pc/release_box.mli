(** Empties one PC box by releasing every Pokémon in it, which only a save makes
    permanent: from the overworld facing a PC, over MOVE POKéMON. Every occupied
    slot is checked ({!Release_check}) before the first is released, and each
    again right before its own release. New: the fork releases nothing. The
    menus are pret pokefirered's [Task_ReleaseMon]
    (src/pokemon_storage_system_tasks.c). *)

val run :
  log:(string -> unit) ->
  Release_check.game_steps ->
  Release_box_args.t ->
  (unit, Pokemon_engine.Failure.cause) result
(** The box empty and the PC closed; a box empty already is left alone. Any
    failure closes the PC and says why by its code: {!Release_check.check}'s, or
    [release_came_back] for the last Pokémon that knows a needed move. *)
