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

val open_map : game_steps -> (unit, Engine_run.Failure.cause) result
(** Y, and Y again if the map has not shown within 5 s; [map_failed] when it has
    not shown 5 s after the second. *)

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
(** Map fast travel, adapted from PokemonSV_AutoStoryTools.cpp and
    PokemonSV_WorldNavigation.cpp in the fork. Deliberately simplified: opens
    the map with Y, watches it 2.5 s for the "Switching between Maps" tutorial
    page (the first map opened with two regions unlocked shows it about 2 s in,
    and a press then is dropped) and presses A on each page (at most 4, else
    [map_failed]). When the route switches region, presses R (2 s for the other
    map to show) until {!Sv_readers.Map_region} reads the region, at most twice
    as R cycles three maps (else [map_failed]). Then applies at most one ZR/ZL
    zoom press, moves the cursor in the route's stick pulses
    ({!Sv_rules.Fly_route}; 250 ms released between pulses, 800 ms after the
    last) without a flypoint detector or cursor-snap retry loop, then flies from
    the menu at the cursor as {!fly_here} does. The fork's fly stays on one map.
*)

val fly_here : game_steps -> (unit, Engine_run.Failure.cause) result
(** On the map, flies to the flypoint under the cursor, as the fork's fly from
    the map, with its check for the "Fly here" row
    (PokemonSV_WorldNavigation.cpp): A (1.2 s after), then up to 2 s for a menu
    at the cursor ({!Sv_readers.Map_place_menu}, read once the map's frame has
    gone); while none opens and the map still shows, A again, at most 3 presses
    (else [fly_failed]). A menu with no "Fly here" (the cursor is off a
    flypoint) fails at once as [fly_failed], where the fork returns false to its
    caller. On "Fly here", A on it and A on "Fly to this spot?" (1.2 s apart),
    then up to 30 s for the overworld (else [fly_failed]). The fork presses each
    A as it sees the menu and the prompt, and waits 2 minutes. *)

val fly_to_overlapping_flypoint :
  game_steps -> (unit, Engine_run.Failure.cause) result
(** As the fork's fly to the flypoint the player stands on
    (PokemonSV_WorldNavigation.cpp), which its AutoStory segments use to prove a
    walk ended at a Pokémon Center: opens the map with Y (the cursor on the
    player), clears its "Switching between Maps" page as {!fly} does, zooms out
    once with ZL (320 ms, 800 ms after), then {!fly_here}. A menu with no "Fly
    here" (no flypoint under the player) fails as [fly_failed], where the fork
    fails with "Failed to reset to overlapping Pokecenter.". The fork's map
    opening also waits for the overworld and fixes a rotating map, and a wild
    battle that starts is played out and the fly tried again; here the event
    before it ends in the overworld, and a battle fails the fly. *)
