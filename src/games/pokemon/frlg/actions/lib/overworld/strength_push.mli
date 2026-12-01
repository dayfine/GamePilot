(** The ["push_boulder"] game action: the boulder in the event's direction,
    Strength used if the event says so, and pushed [tiles] tiles with the player
    behind it, every tap read off the screen ({!Boulder_push}). The fork's
    [push_boulder] event (Programs/AutoStory/PokemonFRLG_AutoStoryEvents.cpp)
    with [use_strength] and [ConsoleBoulderPresses]
    (Programs/AutoStory/PokemonFRLG_AutoStoryBoulderPresses.cpp).

    Strength's A is followed by the fork's quiet watch ({!Quiet_overworld}, its
    [NOTHING_QUIET] 1 s within [NOTHING_LOOK_TIMEOUT] 3 s): a quiet overworld
    means no boulder ([strength_no_prompt]). A tap that was stopped is cleared
    as the fork's [clear_interrupt] clears it: the quiet overworld
    ([AFTER_BATTLE_QUIET] 1 s within [BATTLE_EXIT_TIMEOUT] 10 s); a battle
    showing is run from with the run's flee and the quiet waited out twice (the
    fork's [wait_out_battle_exit], then its own wait), a box is closed and the
    quiet waited for again; the tap is tried again only on a quiet overworld.

    Where we differ: after the watch saw something, the question is answered as
    {!Cut_tree} answers its own ({!Menu_input.answer_yes}: A on each page, the
    arrow read on the Yes/No box), not by the fork's [answer_yes_no] with B on
    the pages and its 60 s cap; its message and a box that stopped a tap are
    closed with the talk settle ({!Menu_input.settle_back}, its own cap), not
    the fork's [mash_until_overworld] with its 300 s and 20 s ([BOX_TIMEOUT])
    caps. The no-boulder failure names the direction, not the fork's map
    position.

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
    it; what stopped a tap cleared as the fork's [clear_interrupt] does, a
    battle run from with the run's flee. *)

val run : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** The action, the player reckoned behind the boulder when it passed, or where
    the taps left them when it stopped short ([boulder_push]). *)
