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
}
(** What the menu steps read. *)

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  now : unit -> float;  (** The daemon's clock, ms. *)
  failed : string -> string -> Engine_run.Failure.cause;
      (** A failure of that kind with that text, as the checkpoint words it. *)
  log : string -> unit;
}
(** What the menu steps read and do in the game. *)

val back_to_overworld :
  game_steps -> gap_ms:int -> (unit, Engine_run.Failure.cause) result
(** [gap_ms] first, then B every [gap_ms], at most 10, until the overworld;
    [overworld_failed] after the tenth. *)

val ensure_overworld : game_steps -> (unit, Engine_run.Failure.cause) result
(** Waits briefly for the overworld to be available, without controller input.
*)

val open_menu : game_steps -> (unit, Engine_run.Failure.cause) result
(** X, then the menu open within 10 s. Else, as the fork's
    [enter_menu_from_overworld] (PokemonSV_MenuNavigation.cpp): for up to a
    minute, X each time the overworld shows (looked for 3 s at a time), until
    the menu; else [menu_failed]. The fork loops this way from the start; here
    the first X keeps its 10 s wait, so a run where it works is unchanged. *)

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
(** Map fast travel, adapted from PokemonSV_AutoStoryTools.cpp and
    PokemonSV_WorldNavigation.cpp in the fork. Deliberately simplified: opens
    the map with Y, watches it 2.5 s for the "Switching between Maps" tutorial
    page (the first map opened with two regions unlocked shows it about 2 s in,
    and a press then is dropped) and presses A on each page (at most 4, else
    [map_failed]). When the route switches region, presses R (2 s for the other
    map to show) until {!Sv_readers.Map_region} reads the region, at most twice
    as R cycles three maps (else [map_failed]). Then applies at most one ZR/ZL
    zoom press, moves the left stick along the route's tilt for its hold without
    a flypoint detector or cursor-snap retry loop, confirms with three A presses
    (1.2 s apart), and waits up to 30 s for the overworld. The fork's fly stays
    on one map. *)
