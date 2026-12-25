(** The ["push_boulder"] game action: the boulder in the event's direction,
    Strength used if the event says so, and pushed [tiles] tiles with the player
    behind it, every tap read off the screen ({!Boulder_push}). As the fork's
    event does it (Programs/AutoStory/PokemonFRLG_AutoStoryEvents.cpp, its
    Strength and taps in PokemonFRLG_AutoStoryBoulderPresses.cpp). Unlike the
    fork, one blind turn tap faces the boulder (no facing reader), and
    Strength's boxes are mashed ({!Use_strength}). The pose after the push and
    the boulder's new place are reckoned for the walks after it. *)

type args = {
  walk_first : Scripted_walk.step list;
      (** Counted steps to the tile behind the boulder, for a room with no map
          to plan a route on. Default none. *)
  direction : Grid_geometry.Direction.t;
  tiles : int;  (** From 1. *)
  activate : bool;
      (** A on the boulder and YES first: Strength is not on yet on this map.
          Default false. *)
  onto_switch : bool;
      (** The last tile is a floor switch whose script shakes the screen and
          holds the player: the tap is read once that is over. Default false. *)
  expect : string list;
      (** Lines, as {!Talk_check}'s, of which the box the switch opens must show
          one, or the push fails. Default none: no box is waited for. *)
}
(** The event's args. *)

val args_of : Json_field.obj -> (args, Pokemon_engine.Failure.cause) result
(** [{"walk_first", "direction", "tiles", "activate", "onto_switch", "expect"}];
    [bad_args] naming the field, for an [expect] without [onto_switch], or for a
    [walk_first] with a warp. *)

val behind_boulder :
  Pokemon_engine.Pose.observed -> args -> Pokemon_engine.Pose.observed
(** Where [walk_first] leaves the player, from where they stood. *)

val checkpoint_game_steps :
  Checkpoint_state.t -> expect:string list -> Boulder_push.game_steps
(** The taps on the console, each read from a shot before it and the still shot
    after it ({!Boulder_push.still_shot}); what stopped a tap cleared as the
    fork clears it, a battle run from with the run's flee. *)

val run : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** The action, the player reckoned behind the boulder when it passed, or where
    the taps left them when it stopped short ([boulder_push]); [no_pose] with no
    reckoned pose. *)
