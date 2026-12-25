(** Which game the console runs, read on HOME by its tile's title
    ({!Home_title}), which HOME writes over the cursor's tile, the running
    game's. A runner's check before an attempt that does not follow a pass: a
    console may hold two games of one family. New here, no fork code.

    The game is entered only once its title matches and it is known to be open;
    else the console is left on HOME, wherever it started. *)

type title = {
  name : string;  (** The game, for the log and errors. *)
  shows : Effects.measurements -> bool;
      (** Its title shows over HOME's row on that frame. *)
}
(** One game whose title can be read. *)

type game_steps = {
  light_home : unit -> (unit, string) result;
      (** HOME lit, its titles readable ({!Console_park.light_home}), from a
          game too. An error, nothing pressed, on a dialog known to be over HOME
          ({!Check_online}, {!System_error_dialog}). *)
  game_open : unit -> (bool, string) result;
      (** The game on the cursor's tile is open: X asks to close it, B leaves
          the question. HOME writes a closed game's title too. *)
  back_to_open_game : unit -> (unit, string) result;
      (** Into the open game ({!Console_park.resume_suspended}). *)
  running_title : unit -> string option;
      (** The name of the game whose title shows over the cursor's tile, if any
          known one does. *)
  log : string -> unit;  (** Writes a line to the run's log. *)
}
(** What {!check} reads and does on the console. *)

val check : game_steps -> name:string -> (unit, string) result
(** [Ok ()] in [name]'s game, else an error naming the game HOME's cursor is on.
    HOME, the title read, the game seen to be open, then into it, once. Logs the
    outcome. *)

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
