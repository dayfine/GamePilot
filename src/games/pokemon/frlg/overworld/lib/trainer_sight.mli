(** Where a walk crosses the sight of the trainers on the maps, and how long a
    trainer who saw the player takes to walk up and speak. Ported from the
    fork's Overworld/PokemonFRLG_OverworldMap (a trainer who wanders may look
    from any tile of their box, each way they look; unlike the fork, one who
    walks a loop looks only from the box's edge, where the loop runs) and
    Overworld/PokemonFRLG_OverworldTrainerCrossing. A trainer who sees the
    player freezes them on that tile, walks up and speaks; the battle leaves the
    player facing the way they stepped (pokefirered src/trainer_see.c). *)

open Grid_maps
open Grid_geometry

type trainer = { map : int; at : Tile_pos.t }
(** A trainer, by their map and the tile the map puts them on, as the fork tells
    trainers apart. *)

val seeing :
  Frlg_steps.world ->
  beaten:trainer list ->
  Connected_maps.place ->
  trainer list
(** The trainers on the place's map, shown and not in [beaten], who may see its
    tile: from any tile they may stand on, along each way they look, up to their
    sight and stopping at a wall. *)

val sight_onto :
  Frlg_steps.world -> beaten:trainer list -> Connected_maps.place -> int
(** The farthest sight of {!seeing}'s trainers: how far one may walk up. 0 when
    none may see the tile. *)

val walked_up :
  Frlg_steps.world ->
  trainer ->
  Connected_maps.place ->
  Connected_maps.place list
(** Where the trainer may stand once walked up to the player on the place: the
    tile beside the player toward each tile they may have looked from, as the
    fork's Overworld/PokemonFRLG_OverworldReanchor puts them. *)

val away_from_home : Frlg_steps.world -> trainer -> Frlg_steps.world
(** The world with the trainer off the tile the map puts them on, and not
    wandering from it: they walked up to the player and stay there until the map
    loads again. *)

val notice_ms : int
(** 1500: from the step a trainer saw to the start of their walk up, the "!"
    (the fork's Overworld/PokemonFRLG_OverworldTrainerCrossing; not measured on
    the console). *)

val speaks_ms : int
(** 1000: from the walk up's end to the trainer's text (the fork's, same file).
*)

val exclamation_ms : int
(** 1000: the "!" over a trainer who saw the player, before they walk up:
    pokefirered's [sAnimCmd_ExclamationMark1] (4 + 4 + 52 frames), which
    [TrainerSeeFunc_WaitExclMark] waits out (src/trainer_see.c). *)

val walk_up_tile_ms : int
(** A walking tile (16 frames): each tile of a trainer's walk up
    ([TrainerSeeFunc_TrainerApproach], a normal walk). *)

val text_after_walk_up_ms : int
(** 300: from the end of the walk up to their text read on the screen (the turn
    to the player, the script's start, the box drawn, the capture's lag), as
    measured on a Switch. *)

val text_shows_ms : distance:int -> int
(** From the moment a trainer [distance] tiles away sees the player to their
    text on the screen: {!exclamation_ms}, a {!walk_up_tile_ms} for each tile
    between them, then {!text_after_walk_up_ms}. GamePilot's own, from
    pokefirered: the fork watches {!full_watch_ms} after each step. *)

val distances : Frlg_steps.world -> trainer -> Connected_maps.place -> int list
(** How far the trainer may stand from the place when they see it: one for each
    tile they may stand on and see it from. Empty when they never see it. *)

val always_sees : Frlg_steps.world -> trainer -> Connected_maps.place -> bool
(** Whether the trainer stands still, looks one way and sees the place: they see
    a player on it at once, where one who turns or walks may see them later or
    not at all. *)

val full_watch_ms : approach_tiles:int -> int
(** How long the fork watches after a seen step: {!notice_ms}, a walking tile
    for each of [approach_tiles], then {!speaks_ms}. *)
