(** The ["push_boulder"] game action: the boulder in the event's direction,
    Strength used if the event says so, and pushed [tiles] tiles with the player
    behind it, every tap read off the screen ({!Boulder_push}). As the fork's
    event does it (Programs/AutoStory/PokemonFRLG_AutoStoryEvents.cpp, its
    Strength and taps in PokemonFRLG_AutoStoryBoulderPresses.cpp). Unlike the
    fork, one blind turn tap faces the boulder (no facing reader), and the
    question and boxes close with the talk settle. The pose after the push and
    the boulder's new place are reckoned for the walks after it. *)

type args = {
  direction : Grid_geometry.Direction.t;
  tiles : int;  (** From 1. *)
  activate : bool;
      (** A on the boulder and YES first: Strength is not on yet on this map.
          Default false. *)
}
(** The event's args. *)

val args_of : Json_field.obj -> (args, Pokemon_engine.Failure.cause) result
(** [{"direction", "tiles", "activate"}]; [bad_args] naming the field. *)

val checkpoint_game_steps : Checkpoint_state.t -> Boulder_push.game_steps
(** The taps on the console, each read from a shot before it and the still shot
    after it ({!Boulder_push.still_shot}); what stopped a tap cleared as the
    fork clears it, a battle run from with the run's flee. *)

val run : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** The action, the player reckoned behind the boulder when it passed, or where
    the taps left them when it stopped short ([boulder_push]); [no_pose] with no
    reckoned pose. *)
