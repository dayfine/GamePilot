(** The ["push_boulder"] game action: the boulder in the event's direction,
    Strength used if the event says so, and pushed [tiles] tiles with the player
    behind it, every tap read off the screen ({!Boulder_push}). The fork's
    [push_boulder] event (Programs/AutoStory/PokemonFRLG_AutoStoryEvents.cpp)
    with [use_strength] and [ConsoleBoulderPresses]
    (Programs/AutoStory/PokemonFRLG_AutoStoryBoulderPresses.cpp).

    Where we differ: the A for Strength is answered as {!Cut_tree} answers its
    question ({!Menu_input.answer_yes}, failing as [strength_no_prompt] when no
    page or question comes), not by the fork's quiet-overworld watch; and the
    tap that was stopped is cleared by watching
    {!Frlg_overworld.Route_walk.after_wild_leg_watch_ms} for a battle (run from
    with the run's flee) or a box (closed), not for the fork's quiet overworld.
    The player's pose after the push is reckoned here, as the fork's run state
    does after the event. *)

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

val still_poll_ms : int
(** 100: the fork's [BOULDER_STILL_POLL], between the shots after a tap. *)

val still_polls : int
(** 5: the fork's [BOULDER_STILL_POLLS]. *)

val checkpoint_game_steps : Checkpoint_state.t -> Boulder_push.game_steps
(** The taps on the console, each read from shots before it and once still after
    it; a battle the push set off run from with the run's flee. *)

val run : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** The action, the player reckoned behind the boulder when it passed, or where
    the taps left them when it stopped short ([boulder_push]). *)
