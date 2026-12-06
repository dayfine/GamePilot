(** Which game the console runs, read on HOME by its tile's title
    ({!Home_title}): HOME from a game leaves the cursor on the running game's
    tile, whose title HOME writes over the row. A runner's check, before an
    attempt that does not follow a pass, that the console runs the game the run
    is for (console A holds Scarlet and Violet, 2026-12-05: a Violet run played
    Scarlet's save). New here, no fork code: the fork's programs trust the
    operator to have started the right game. The console is left in the game it
    was found in, matching or not. *)

type title = {
  name : string;  (** The game, for the log and errors: ["Pokémon Scarlet"]. *)
  shows : Effects.measurements -> bool;
      (** Its title shows over HOME's row on that frame. *)
}
(** One game whose title can be read. *)

type game_steps = {
  go_home : unit -> (unit, string) result;
      (** HOME from the game ({!Console_park.park}). *)
  running_title : unit -> string option;
      (** The name of the game whose title shows over the cursor's tile, if any
          known one does. *)
  back_to_game : unit -> (unit, string) result;
      (** Back to the game on the cursor's tile
          ({!Console_park.resume_on_cursor}). *)
  log : string -> unit;  (** Writes a line to the run's log. *)
}
(** What {!check} reads and does on the console. *)

val check : game_steps -> name:string -> (unit, string) result
(** HOME, the title read, back to the game; [Ok ()] when the title is [name]'s,
    else an error naming the game that runs (or saying no known title shows).
    Logs ["[Game] <name> runs."] or the error. *)

val title_wait_ms : int
(** 2000: how long {!live_game_steps} waits for a known title once HOME shows.
*)

val live_game_steps :
  log:(string -> unit) ->
  picture:Wire.box ->
  tile:Home_screen.tile_color ->
  title list ->
  game_steps
(** On the live console; the caller subscribes the titles' probes. [tile] is the
    game's colour for {!Console_park}, which reads HOME. *)
