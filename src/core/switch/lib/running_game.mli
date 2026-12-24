(** Which game the console runs, read on HOME by its tile's title
    ({!Home_title}), which HOME writes over the cursor's tile, the running
    game's. A runner's check before an attempt that does not follow a pass: a
    console may hold two games of one family. New here, no fork code.

    Found in a game, the console is left in it, matching or not. Found on HOME
    or the user select, it enters the game only once the title matches and the
    game is known to be open, else it is left on HOME. *)

type title = {
  name : string;  (** The game, for the log and errors. *)
  shows : Effects.measurements -> bool;
      (** Its title shows over HOME's row on that frame. *)
}
(** One game whose title can be read. *)

type game_steps = {
  on_home : unit -> bool;
      (** HOME, lit or dimmed, or the user select is on screen. *)
  light_home : unit -> (unit, string) result;
      (** HOME lit, its titles readable ({!Console_park.light_home}). *)
  game_open : unit -> (bool, string) result;
      (** The game on the cursor's tile is open: X asks to close it, B leaves
          the question. HOME writes a closed game's title too. *)
  back_to_open_game : unit -> (unit, string) result;
      (** Into the open game ({!Console_park.resume_suspended}). *)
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
(** [Ok ()] in [name]'s game, else an error naming the game that runs (or saying
    no known title shows, or that no game is open).

    From a game: HOME, the title read, back to the game. From HOME: the title
    read, the game seen to be open, then into it, once. Logs the outcome. *)

val title_wait_ms : int
(** 2000: how long {!live_game_steps} waits for a known title once HOME shows.
*)

val live_game_steps :
  log:(string -> unit) ->
  picture:Wire.box ->
  tile:Home_screen.tile_color ->
  title list ->
  game_steps
(** On the live console; the caller subscribes the titles' probes and HOME's.
    [tile] is the game's colour for {!Console_park}, which reads HOME. *)
