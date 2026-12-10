(** The ["thin_ice_drop"] game action: through a thin-ice tile of Icefall Cave
    1F to the same tile of B1F, on purpose. A step onto thin ice cracks it, a
    step onto cracked ice breaks it, and the map's script drops the player
    through a hole warp (pokefirered IcefallCaveIcePerStepCallback,
    src/field_tasks.c; FourIsland_IcefallCave_1F_EventScript_FallDownHole;
    ScrCmd_warphole, src/scrcmd.c). GamePilot's own: the fork has no Icefall
    Cave. The plan declares the tile landed on. *)

type game_steps = {
  turn : Grid_geometry.Direction.t -> unit;
      (** A tap that turns the player to face that way without a step. *)
  step : Grid_geometry.Direction.t -> unit;
      (** One step that way, faced already. *)
  wait_fall : unit -> (unit, Pokemon_engine.Failure.cause) result;
      (** The fall waited out, until the player takes input on the floor below.
      *)
}
(** What the drop does in the game. *)

val direction_of_args :
  Json_field.obj ->
  (Grid_geometry.Direction.t, Pokemon_engine.Failure.cause) result
(** The args' ["direction"], the way to the thin ice from the tile beside it;
    [bad_args] naming the field otherwise. *)

val drop :
  game_steps ->
  facing:Grid_geometry.Direction.t option ->
  Grid_geometry.Direction.t ->
  (unit, Pokemon_engine.Failure.cause) result
(** From the tile beside the thin ice: onto it (it cracks), back, onto it again
    (it breaks), then the fall. A turn before each step the player does not
    face. *)

val fall_settle_ms : int
(** 1000: after the fade-in on the floor below, the fall from above the screen
    and the camera's shake, during which the game takes no step (about 35
    frames, FallWarpEffect_3 to _6). *)

val checkpoint_game_steps : Checkpoint_state.t -> game_steps
(** The steps on the console. *)

val run : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** The action from the reckoned facing. Fails as [bad_args] (repeats) when the
    args are bad or the event declares no pose after it (the tile below); as
    [no_warp_fade] or [fade_stuck] when no fall shows. *)
