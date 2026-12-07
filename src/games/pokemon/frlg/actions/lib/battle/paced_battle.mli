(** Finding a wild battle by pacing, for an action that fights wild battles on a
    spot: one step [pace] from the patch's grass tile and back
    ({!Pacing_steps.find_encounter}, the fork's find_paced_encounter()). The
    fork's grind and PP drain turn in place instead ([spin_for_encounter()],
    Programs/MailGlitch/PokemonFRLG_MailGlitchBattle), reading the facing;
    GamePilot has no facing reader, and turning blind steps off the grass. *)

val reckoned :
  Pokemon_engine.Pose.observed option -> Pokemon_engine.Pose.observed
(** The player's reckoned pose; fails as [position_unknown] without one. *)

val find :
  log:(string -> unit) ->
  pace:Grid_geometry.Direction.t ->
  patch:Grid_geometry.Tile_pos.t ->
  stands:(Pokemon_engine.Pose.observed -> unit) ->
  Pokemon_engine.Pose.observed ->
  unit
(** From where the player is reckoned to stand, which must be the patch or one
    tile [pace] from it (as the last search left them; else it fails as
    [off_patch]): paced until a wild battle starts, [stands] told where the
    player then stands. Fails as [no_encounter] after {!Pacing.max_steps} steps.
*)

val back_on_patch :
  pace:Grid_geometry.Direction.t ->
  Pokemon_engine.Pose.observed ->
  Pokemon_engine.Pose.grid
(** The patch the player started on, facing [pace]: where an action that paced
    from it ends. *)
