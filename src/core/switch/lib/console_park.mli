(** Parking the Switch on its HOME menu while no program drives it, and resuming
    the game from there. New here, no fork code: the fork's own HOME steps
    (NintendoSwitch_GameEntry) close and restart the game, which would lose a
    run's place.

    Resuming selects the game's tile and presses A: it resumes, or launches
    through the user select. Any other screen that A brings up gets no press and
    is an error ({!After_launch_press}), as the capture card's no-signal bars
    are for {!park} and {!resume} ({!No_signal.message}). *)

(** How {!resume} or {!resume_on_cursor} returned to the game. *)
type resumed =
  | Already_in_game  (** HOME was not on screen: nothing pressed *)
  | Resumed  (** A on HOME showed the game *)
  | Launched  (** A on HOME showed the user select: the game started anew *)

val park :
  log:(string -> unit) ->
  picture:Wire.box ->
  Home_screen.tile_color ->
  (unit, string) result
(** HOME, then waits for the HOME menu. [picture] is where the game picture sits
    in the frame (the daemon's [hello] viewport). Already on HOME: nothing (a
    HOME press there would resume the game), dimmed or not. On the user select:
    B back to HOME. *)

val park_and_close :
  log:(string -> unit) ->
  picture:Wire.box ->
  ?tile:Home_screen.tile_color ->
  unit ->
  (unit, string) result
(** Returns to the Switch HOME menu ({!park}) and closes the running game
    ({!Game_entry.close_game}). Already on HOME with no game running: succeeds
    after checking for the close-game popup. *)

val resume :
  log:(string -> unit) ->
  picture:Wire.box ->
  Home_screen.tile_color ->
  (resumed, string) result
(** From HOME (or the user select) back to the game, as above. X on its tile
    tells first whether the game is open ({!Open_tile}): one that is not must
    load through black. A dimmed HOME gets B first, for the light (nothing on
    HOME); so does the eShop's closing question, which reads as one. *)

val resume_on_cursor :
  log:(string -> unit) ->
  picture:Wire.box ->
  Home_screen.tile_color ->
  (resumed, string) result
(** {!resume}, but on a lit HOME A goes to the tile under the cursor, taken as
    the game's and open, not looked for by its colour nor asked with X. The
    caller answers for that: {!Running_game} reads the title first,
    [gamepilot console resume] with GAMEPILOT_LAB_GAME unset does not. *)

val suspended_steady_ms : float
(** 500: how long the picture must be the game's for {!resume_suspended}; the
    other resumes wait 1500, for a closed game's sake. *)

val resume_suspended :
  log:(string -> unit) ->
  picture:Wire.box ->
  Home_screen.tile_color ->
  (resumed, string) result
(** {!resume_on_cursor} for a game known to be open: the caller has seen HOME's
    "Close software?" popup for it ({!Running_game}). *)

val light_home :
  log:(string -> unit) ->
  picture:Wire.box ->
  Home_screen.tile_color ->
  (unit, string) result
(** {!park}, then B on a dimmed HOME: HOME ends up lit, so that its titles can
    be read and the next press counts. *)

val resumed_to_string : resumed -> string
(** Short log label for a {!resumed} outcome. *)
