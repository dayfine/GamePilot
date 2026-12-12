(** The map check (docs/design/SV-Walk-Compass-And-Map-Check.md): the player's
    position read from the map screen, for a walk whose minimap read is lost.
    The map is opened, its view fixed and zoomed as the fork does
    (Programs/PokemonSV_MenuNavigation.cpp,
    AutoStory/PokemonSV_AutoStoryTools.cpp), read up to {!reads} times until a
    read stands or repeats, then closed; a tutorial page is turned only if it
    reads. Not in the fork, which never reads the player's place on the map. *)

type game_steps = {
  menu : Overworld_menu.game_steps;
      (** Opens the map, reads its view and goes back to the overworld. *)
  read_position :
    around:Sv_readers.Minimap_position.point * float ->
    Sv_readers.Minimap_position.match_result option;
      (** {!Sv_readers.Map_position.read_match} on the latest frame. *)
  read_battle_menu : unit -> bool;
      (** A wild battle's menu shows: one that began as the map closed (a
          crowded cave), left to the walk to fight. *)
}
(** What the map check reads and does in the game. *)

val reads : int
(** Reads of the map window before giving up (3). *)

val low_min_score : float
(** The least score (0.40) a read under {!Sv_readers.Map_position.min_score} may
    have and still stand near the hint ({!read}). *)

val hint_agree_px : float
(** How near the hint (30 map px) a low read must lie to stand ({!read}). *)

val window_min_score : float
(** The least score (0.55) of a read that stands anywhere inside the searched
    window, however far from the hint ({!read}): an aim's window covers its
    whole leg. *)

val repeat_px : float
(** Two reads of the map this close (2 map px), with scores within
    {!repeat_score}, are the same read: the map is a still picture, and the
    check stops reading. *)

val repeat_score : float
(** How close two reads' scores (0.02) are for {!repeat_px}. *)

val read :
  game_steps ->
  around:Sv_readers.Minimap_position.point * float ->
  (Sv_readers.Minimap_position.point, Engine_run.Failure.cause) result
(** The first read within [radius] of [hint] that stands (over the reader's bar,
    or a low one near [hint]), the map closed whatever the read. [map_failed]
    when the map won't open or fix its view, or, unpressed, off the overworld;
    [map_position_not_read] when nothing stands. *)

val read_point :
  game_steps ->
  around:Stick_walk.Map_leg.point * float ->
  (Stick_walk.Map_leg.point, Engine_run.Failure.cause) result
(** {!read} on a walk's map points ({!Map_walk.game_steps.read_on_map}). *)
