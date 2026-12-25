(** One ball thrown in a wild battle, chosen by the name its row reads: rows
    move as stacks run out or are sorted, so a row may hold another ball.
    GamePilot's own module (the fork throws by row). *)

(** Which ball a throw takes. *)
type choice =
  | Named  (** The ball the throw names, wherever it is in the pocket. *)
  | Named_or of string list
      (** The ball the throw names, else the first of these in the pocket. A
          Master Ball among them is never taken. *)
  | On_row of { row : int; master_ok : bool }
      (** Whatever ball is on this row, from 0. Without [master_ok] a Master
          Ball there is not thrown. *)

(** What came of one throw. *)
type outcome =
  | Thrown of string  (** The name read on the screen (["LUXURY BALL"]). *)
  | No_ball of string
      (** The pocket has none to throw: what was looked for. The bag is closed.
      *)
  | Not_thrown of string
      (** Why the ball under the cursor was not thrown; the bag is closed. *)

type game_steps = {
  open_balls : unit -> unit;
      (** From the action menu: the Poké Balls pocket, cursor on its top row. *)
  move_to_ball : string -> bool;
      (** From the top row: onto the ball a slug names; [false] if not read. *)
  move_to_top : unit -> unit;  (** Back to the pocket's top row. *)
  move_down : int -> unit;  (** Down this many rows. *)
  read_cursor : unit -> string option;  (** The name on the cursor's row. *)
  close_bag : unit -> unit;  (** Back to the action menu. *)
  throw_at_cursor : unit -> unit;  (** A, then USE, until the bag is gone. *)
}
(** The bag as a throw uses it: opened from the battle, its cursor moved and
    read, and the ball thrown. *)

val console_game_steps : game_steps
(** On the console's bag, for a caller inside {!Menu_input.run}. *)

val named_or_next_best : choice
(** A possible shiny's: the ball the throw names, else an Ultra, Great or Poké
    Ball, in that order. *)

val named_master : string -> bool
(** Whether a plan's ball slug is the Master Ball. *)

val throw_with :
  game_steps -> log:(string -> unit) -> choice -> string -> outcome
(** The throw on these steps. The ball under the cursor is read before the A,
    and logged; a name that does not read is read once more, and a ball not
    found is looked for once more from the top. *)

val throw :
  log:(string -> unit) ->
  choice ->
  string ->
  (outcome, Pokemon_engine.Failure.cause) result
(** {!throw_with} on the console's bag. *)
