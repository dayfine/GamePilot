(** The reads and presses a flow through a game's menus is made of: a wait, a
    button press (held 80 ms), a poll of the screen until a check holds (a read
    every 250 ms), and the first D-pad step across a grid of cells, column
    first. Moved out of PLZA's new game (PokemonLZA_AutoStoryNewGame.cpp's
    wait_for_frame and grid_moves) for the second game's new game. Unlike
    {!Screen_poll}, the HOME menu does not end a poll: these flows start there.
*)

type 'screen game_steps = {
  read_screen : unit -> 'screen;
      (** Read the screen once the inputs are done. *)
  submit : Wire.command list -> unit;
      (** Send inputs and return once they are done. *)
  now : unit -> float;  (** The daemon's clock, in ms. *)
}
(** What a menu flow reads and does on the console. *)

val poll_ms : int
(** The gap between two reads of {!wait_for} (250 ms). *)

val wait : _ game_steps -> int -> unit
(** Waits that many ms. *)

val press : _ game_steps -> Wire.button -> int -> unit
(** [press steps button release_ms]: the button held 80 ms, then released
    [release_ms]. *)

val wait_for : 'screen game_steps -> timeout_ms:int -> ('screen -> bool) -> bool
(** Reads until the check holds, {!poll_ms} apart, up to [timeout_ms] on the
    daemon's clock (from before the first read); whether it held. *)

val first_move : from:int * int -> to_:int * int -> Wire.button option
(** The first D-pad direction from one (column, row) cell to another: Right or
    Left while the columns differ, then Down (the row grows) or Up; [None] on
    the cell itself. *)
