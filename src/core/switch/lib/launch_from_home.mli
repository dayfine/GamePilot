(** A new game's first steps on the Switch HOME menu: HOME must read (lit)
    within 2 s, else B (80 ms, released 1 s) to wake a dimmed screen and HOME
    within 2 s more; then the game's launch. Moved out of PLZA's new game
    (PokemonLZA_AutoStoryNewGame.cpp) for the second game's new game; the B is
    ours (the fork's HOME detector, NintendoSwitch_HomeMenuDetector.cpp, misses
    a dimmed HOME, and B does nothing else there). *)

(** Why it stopped. *)
type error =
  | Not_on_home  (** HOME did not read, even after the B. *)
  | Launch_failed of string  (** The launch's own error. *)

val run :
  'screen Menu_input.game_steps ->
  log:(string -> unit) ->
  on_home:('screen -> bool) ->
  launch:(unit -> (unit, string) result) ->
  (unit, error) result
(** On HOME (waking it once if need be), logs ["starting on the Switch HOME."]
    and launches. Logs
    ["HOME not detected; pressing B once to wake a dimmed screen."] before the
    B. *)
