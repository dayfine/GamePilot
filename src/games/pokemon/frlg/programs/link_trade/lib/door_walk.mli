(** One console's walk from below the Trade Center's door on 2F, where the
    link's end leaves the player (x = 9, y = 4), out of the Pokemon Center:
    south to the stairs' row, west down the stairs, east along 1F's row 6 to the
    door's column (x = 7) and out. GamePilot's own; both ends of the walk are
    read ({!Frlg_readers.Upstairs_column}, {!Frlg_readers.Downstairs_column}).
*)

type game_steps = {
  read_upstairs : unit -> int option;  (** The player's x on 2F. *)
  read_downstairs : unit -> int option;
      (** The player's x on 1F (1 to 6), waiting out the stairs. *)
  tap : Grid_geometry.Direction.t -> unit;  (** One D-pad tap. *)
  turn : Grid_geometry.Direction.t -> unit;
      (** A tap too short for a step: only turns the player. *)
  walk_out : unit -> (unit, string) result;
      (** From x = 7 on 1F's row 6 south through the door, its fade waited out.
      *)
  log : string -> unit;
}
(** What the walk reads and does in the game. *)

val max_column_taps : int
(** How many taps the walk may spend on 1F bringing the player to x = 6. *)

val walk_tries : int
(** How many times the walk heads for the stairs, each time after the first from
    the counter again. *)

val walk : game_steps -> (unit, string) result
(** The whole walk; a player who misses the stairs (a dropped tap) tries again
    from the counter. [Error] when a column does not read where it should or
    1F's x = 6 is not reached within {!max_column_taps}; x = 7, the door's, is
    one tap east of the last column the 1F reader sees. *)
