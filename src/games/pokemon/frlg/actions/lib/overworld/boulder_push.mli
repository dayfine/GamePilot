(** A Strength boulder pushed [tiles] tiles, tap by tap, and where the push
    leaves the player, as the fork pushes one
    (Programs/AutoStory/PokemonFRLG_AutoStoryBoulders.cpp), with the shot taken
    once the screen is still after each tap
    (Programs/AutoStory/PokemonFRLG_AutoStoryBoulderPresses.cpp). In FireRed a
    tap into a boulder pushes it while the player walks in place
    ({!Frlg_overworld.Boulder_press}), so each tile takes two taps: one that
    pushes it (the map stays, the boulder moves) and one onto the tile it left
    (the map scrolls). A tap a tile left the player a tile short of where the
    plan had them (fork, console B, 2026-11-16, 19.04b push_south). Pure, so it
    runs in tests against reads made up by hand.

    Where we differ: after a whole push the fork also turns on a floor switch
    whose button the boulder ends on; no FireRed map we walk has one yet. *)

type game_steps = {
  press : Grid_geometry.Direction.t -> Frlg_overworld.Boulder_press.read;
      (** A step tap that way, and what it did. *)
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

val push_tiles : game_steps -> Grid_geometry.Direction.t -> int -> push
(** Pushes the boulder ahead of the player [tiles] tiles that way. A tap that
    did not do what it should is tried once more after
    {!game_steps.clear_interrupt} cleared what stopped it. *)

val still_poll_ms : int
(** 100: the time between two shots of the screen after a tap. *)

val still_polls : int
(** 5: the most shots taken after the first, waiting for a still screen: the
    push's slow slide is over well within them. *)

val still_shot :
  shot:(unit -> Frlg_overworld.Boulder_press.image option) ->
  pause:(unit -> unit) ->
  Frlg_overworld.Boulder_press.image option
(** The screen once it is still after a tap: a shot, then one {!still_poll_ms}
    [pause] apart until two in a row are alike
    ({!Frlg_overworld.Boulder_press.still}) or {!still_polls} more were taken;
    the last shot. As the fork: no first shot is [None] with no polling, and a
    missing shot later stops the polling and keeps the last good one. *)

val walked_to :
  Pokemon_engine.Pose.observed ->
  Grid_geometry.Direction.t ->
  int ->
  Pokemon_engine.Pose.observed
(** Where [n] tiles that way leave the player, facing that way: behind the
    boulder after a whole push, or where a push that stopped short left them. *)
