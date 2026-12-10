(** The map check (docs/design/SV-Walk-Compass-And-Map-Check.md): the player's
    position read from the map screen, for a walk whose minimap read is lost. Y
    opens the map with its cursor on the player ({!Overworld_menu.open_map}, as
    the fork opens it, Programs/PokemonSV_MenuNavigation.cpp); its tutorial's
    pages are turned ({!Overworld_menu.clear_map_tutorial}); a rotating view is
    clicked to the fixed one, as the map tutorial does; one ZR (160 ms, 840 ms
    after) gives the closest zoom, as the fork zooms in before it moves the
    cursor to set a marker (Programs/AutoStory/PokemonSV_AutoStoryTools.cpp).
    Then up to three reads of the map window ({!Sv_readers.Map_position}), 250
    ms apart, and B (160 ms, 800 ms after) back to the overworld, B again every
    2 s until it shows ({!Overworld_menu.back_to_overworld}, as the fork leaves
    the phone).

    Not in the fork, which never reads the player's place on the map. *)

type game_steps = {
  menu : Overworld_menu.game_steps;
      (** Opens the map, reads its view and goes back to the overworld. *)
  read_position :
    around:Sv_readers.Minimap_position.point * float ->
    Sv_readers.Minimap_position.match_result option;
      (** {!Sv_readers.Map_position.read_match} on the latest frame. *)
}
(** What the map check reads and does in the game. *)

val reads : int
(** Reads of the map window before giving up (3). *)

val low_min_score : float
(** The least score (0.40) a read under {!Sv_readers.Map_position.min_score} may
    have and still stand near the hint ({!read}). *)

val hint_agree_px : float
(** How near the hint (30 map px) a low read must lie to stand ({!read}). *)

val read :
  game_steps ->
  around:Sv_readers.Minimap_position.point * float ->
  (Sv_readers.Minimap_position.point, Engine_run.Failure.cause) result
(** [read steps ~around:(hint, radius)]: the player's position within [radius]
    of [hint], a read over {!Sv_readers.Map_position.min_score}, else a low one
    near [hint]; the map is closed whatever the read. [map_failed] when the map
    won't open or fix its view, [map_position_not_read] when nothing stands. *)

val read_point :
  game_steps ->
  around:Stick_walk.Map_leg.point * float ->
  (Stick_walk.Map_leg.point, Engine_run.Failure.cause) result
(** {!read} on a walk's map points ({!Map_walk.game_steps.read_on_map}). *)
