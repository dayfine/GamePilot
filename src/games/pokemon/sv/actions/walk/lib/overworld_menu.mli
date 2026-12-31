(** SV's menus from the overworld, as the AutoStory checkpoints use them: B back
    to the overworld, X to open the main menu, the fork's swap of the starter's
    moves 1 and 3 through it (PokemonSV_AutoStoryTools.cpp's blind presses in
    the starter's summary), and the minimap unlocked from the map (the fork's
    camera turn, PokemonSV_DirectionDetector.cpp). *)

type screen = {
  overworld : bool;  (** {!Sv_readers.Overworld.shown}. *)
  menu_open : bool;
      (** {!Sv_readers.Main_menu.cursor} or {!Sv_readers.Menu_highlight.shown}.
      *)
  map : Sv_readers.Map_screen.t;  (** {!Sv_readers.Map_screen.read}. *)
  map_region : Sv_readers.Map_region.t option;
      (** {!Sv_readers.Map_region.read}: the region's map after a switch. *)
  place_menu : Sv_readers.Map_place_menu.t;
      (** {!Sv_readers.Map_place_menu.read}: the menu A opens at the map's
          cursor. *)
  dialog : Sv_readers.Dialog_box.t;  (** {!Sv_readers.Dialog_box.read}. *)
}
(** What the menu steps read. *)

type game_steps = {
  read_screen : unit -> screen;
  read_pokecenter_icons :
    unit -> Sv_readers.Map_pokecenter_icons.icon list option;
      (** {!Sv_readers.Map_pokecenter_icons.read} on a fresh frame showing the
          map; [None] when the map closed. *)
  read_fast_travel_icons :
    unit -> Sv_readers.Map_fast_travel_icons.icon list option;
      (** {!Sv_readers.Map_fast_travel_icons.read} away from Centers on a fresh
          frame showing the map; [None] when the map closed. *)
  read_map_window : unit -> Sv_readers.Gray_pgm.t option;
      (** {!Sv_readers.Map_shift.read} on a fresh frame of the map. *)
  submit : Wire.command list -> unit;
  now : unit -> float;  (** The daemon's clock, ms. *)
  failed : string -> string -> Engine_run.Failure.cause;
      (** A failure of that kind with that text, as the checkpoint words it. *)
  log : string -> unit;
}
(** What the menu steps read and do in the game. *)

val back_to_overworld :
  ?battle_shown:(unit -> bool) ->
  game_steps ->
  gap_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** [gap_ms] first, then B every [gap_ms], at most 10, until the overworld, or a
    wild battle [battle_shown] reads (the caller's walk fights it);
    [overworld_failed] after the tenth. *)

val ensure_overworld : game_steps -> (unit, Engine_run.Failure.cause) result
(** Waits briefly for the overworld to be available, without controller input.
*)

val open_menu : game_steps -> (unit, Engine_run.Failure.cause) result
(** Open the main menu with X, retrying from the overworld as
    PokemonSV_MenuNavigation.cpp does (here with a longer first wait); fails
    with [menu_failed]. *)

(** What showed after X. *)
type opened =
  | Menu_opened  (** The main menu. *)
  | Dialog_shown
      (** A dialog box showed instead: a talk or a scene the game started. *)
  | Battle_shown
      (** A wild battle's menu showed instead: the battle began as X was
          pressed. *)

val open_menu_unless_interrupted :
  game_steps ->
  battle_shown:(unit -> bool) ->
  (opened, Engine_run.Failure.cause) result
(** {!open_menu}, ended at once by a dialog box or, off the overworld, by a wild
    battle [battle_shown] reads: no press after either shows. *)

val open_map : game_steps -> (unit, Engine_run.Failure.cause) result
(** Y, and Y again if the map has not shown within 5 s and the overworld still
    shows; [map_failed] when it has not shown 5 s after the second, or the
    overworld has gone (a wild battle began) with no map. *)

val clear_map_tutorial : game_steps -> (unit, Engine_run.Failure.cause) result
(** A on each page of the map's tutorial while one shows, at most 4; then
    [map_failed]. *)

val unlock_minimap : game_steps -> (unit, Engine_run.Failure.cause) result
(** Y, the map within 10 s (else [map_failed]), the right stick clicked twice
    (160 ms each, 160 ms after), B (800 ms after), then back to the overworld
    with 7 s between presses. *)

val swap_moves : game_steps -> (unit, Engine_run.Failure.cause) result
(** Back to the overworld (3 s gaps), the menu opened, Left to the party column,
    A, then the fork's presses: A (5 s after), Right to the moves, Y, A on move
    1, Down four times (two to spare for dropped presses), A on move 3; then
    back to the overworld. *)

val fly :
  game_steps ->
  zoom:Sv_rules.Action.map_zoom ->
  route:Sv_rules.Fly_route.t ->
  (unit, Engine_run.Failure.cause) result
(** Fast travel via the map (PokemonSV_AutoStoryTools.cpp,
    PokemonSV_WorldNavigation.cpp): map, tutorials, region, zoom, the route's
    move ({!Map_pan.move}), a snap onto the nearest icon of the route's flypoint
    kind ({!Pokecenter_snap.run}, as the fork's fly picks), then the fly. *)

val fly_here : game_steps -> (unit, Engine_run.Failure.cause) result
(** On the map, flies to the flypoint under the cursor ({!Fly_from_map.fly}): a
    menu with no "Fly here" fails at once, with no B and no snap. *)

val fly_to_overlapping_flypoint :
  game_steps -> (unit, Engine_run.Failure.cause) result
(** Open the map, zoom out once, and fly to the flypoint under the player
    (PokemonSV_WorldNavigation.cpp); fails with [fly_failed] if none is there.
    Unlike the fork, expects the overworld at start and does not recover from
    wild battles. *)
