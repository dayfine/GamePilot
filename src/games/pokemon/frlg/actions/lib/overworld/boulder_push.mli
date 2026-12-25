(** A Strength boulder pushed [tiles] tiles, tap by tap, and where the push
    leaves the player, as the fork pushes one
    (Programs/AutoStory/PokemonFRLG_AutoStoryBoulders.cpp; the shot once the
    screen is still from PokemonFRLG_AutoStoryBoulderPresses.cpp). Each tile
    takes two taps: one pushes the boulder while the player walks in place
    ({!Frlg_overworld.Boulder_press}), one walks onto the tile it left. Pure.
    Unlike the fork, no floor switch is turned on after a push: one whose script
    shakes the screen is waited out ([onto_switch]). *)

type game_steps = {
  press : Grid_geometry.Direction.t -> Frlg_overworld.Boulder_press.read;
      (** A step tap that way, and what it did. *)
  press_onto_switch :
    Grid_geometry.Direction.t ->
    (Frlg_overworld.Boulder_press.read, string) result;
      (** The step tap that puts the boulder onto a floor switch, and what it
          did, read once the switch's script is over. [Error] when the game did
          not say what the plan expects of it. *)
  clear_interrupt : unit -> bool;
      (** After a tap that did not do what the push needs: waits for the
          overworld to be quiet and in the player's control again, past what
          stopped the tap (a box closed, a wild battle run from). Whether it is,
          so the tap may be tried again. *)
}
(** What a push does in the game. *)

type push = {
  walked : int;  (** The tiles the player walked, each read off the screen. *)
  failure : string option;  (** Why the push stopped short, if it did. *)
}
(** How far a push got. *)

val push_tiles :
  ?onto_switch:bool -> game_steps -> Grid_geometry.Direction.t -> int -> push
(** Pushes the boulder ahead of the player [tiles] tiles that way. A tap that
    did not do what it should is tried once more after
    {!game_steps.clear_interrupt} cleared what stopped it. With [onto_switch]
    (default false) the last tile's push is a {!game_steps.press_onto_switch}.
*)

val still_poll_ms : int
(** 100: the time between two shots of the screen after a tap. *)

val still_polls : int
(** 5: the most shots taken after the first, waiting for a still screen: the
    push's slow slide is over well within them. *)

val still_shot :
  shot:(unit -> Frlg_overworld.Boulder_press.image option) ->
  pause:(unit -> unit) ->
  Frlg_overworld.Boulder_press.image option
(** The screen once it is still after a tap: shots {!still_poll_ms} apart until
    two in a row are alike ({!Frlg_overworld.Boulder_press.still}) or
    {!still_polls} more were taken; the last good shot, [None] when the first is
    missing (as the fork). *)

val walked_to :
  Pokemon_engine.Pose.observed ->
  Grid_geometry.Direction.t ->
  int ->
  Pokemon_engine.Pose.observed
(** Where [n] tiles that way leave the player, facing that way: behind the
    boulder after a whole push, or where a push that stopped short left them. *)
