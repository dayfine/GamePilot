(** The ["push_boulder"] game action: the boulder in the event's direction,
    Strength used if the event says so, and pushed [tiles] tiles with the player
    behind it, every tap read off the screen ({!Boulder_push}). As the fork's
    event does it (Programs/AutoStory/PokemonFRLG_AutoStoryEvents.cpp, its
    Strength and taps in
    Programs/AutoStory/PokemonFRLG_AutoStoryBoulderPresses.cpp).

    With no reckoned pose the event fails at once ([no_pose]), as the fork's
    does. Strength's A (160 ms held, 800 ms released) is followed by a quiet
    watch ({!Quiet_overworld}: 1 s quiet within 3 s): a quiet overworld means no
    boulder, and the event fails ([boulder_push], as every failure of Strength
    or the push does in the fork). A tap that was stopped is cleared as the fork
    clears it: the quiet overworld (1 s within 10 s, as after a battle); a
    battle showing is run from with the run's flee and the quiet waited out
    twice, a box is closed and the quiet waited for again; the tap is tried
    again only on a quiet overworld.

    Where we differ: when the reckoned pose faces elsewhere, one blind turn tap
    ({!Frlg_overworld.Route_legs.turn_tap}) turns the player to the boulder; the
    fork reads the player's sprite and taps until it faces that way
    (Overworld/PokemonFRLG_OverworldFacing.cpp), and there is no reader for the
    player's facing here yet. After the watch saw something, the question is
    answered as {!Cut_tree} answers its own ({!Menu_input.answer_yes}: A on each
    page, the arrow read on the Yes/No box), where the fork presses B on the
    pages and gives up after 60 s; its message and a box that stopped a tap are
    closed with the talk settle ({!Menu_input.settle_back}, its own cap), where
    the fork mashes until the overworld with 300 s and 20 s caps. The no-boulder
    failure names the direction, not the fork's map position.

    The player's pose after the push is reckoned here, as the fork's run state
    does after the event, and after a whole push the boulder where it stands
    now, or gone through a hole, for the walks after it
    ({!Frlg_overworld.Frlg_steps.with_boulder_pushed}, the fork's
    [note_boulder_pushed] in
    Programs/AutoStory/PokemonFRLG_AutoStoryBoulders.cpp). *)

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
