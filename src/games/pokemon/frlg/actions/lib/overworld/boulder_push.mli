(** A Strength boulder pushed [tiles] tiles, tap by tap: the fork's
    [push_boulder_tiles] and [boulder_push_outcome]
    (Programs/AutoStory/PokemonFRLG_AutoStoryBoulders.cpp). In FireRed a tap
    into a boulder pushes it while the player walks in place
    ({!Frlg_overworld.Boulder_press}), so each tile takes two taps: one that
    pushes it (the map stays, the boulder moves) and one onto the tile it left
    (the map scrolls). A tap a tile left the player a tile short of where the
    plan had them (fork, console B, 2026-11-16, 19.04b push_south). Pure, so it
    runs in tests against reads made up by hand.

    Where we differ: the fork's boulder_pushed also turns on a floor switch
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

val walked_to :
  Pokemon_engine.Pose.observed ->
  Grid_geometry.Direction.t ->
  int ->
  Pokemon_engine.Pose.observed
(** Where [n] tiles that way leave the player, facing that way: behind the
    boulder after a whole push, or where a push that stopped short left them. *)
