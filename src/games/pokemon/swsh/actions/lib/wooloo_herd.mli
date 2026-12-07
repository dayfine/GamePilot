(** Sword and Shield, Turffield's Gym mission: herd one pen's Wooloo north onto
    its mat. New code, no fork counterpart.

    {b Look, move, look.} Every step looks at a frame, then makes one short
    hold. When wool in the pen is in view, the step chases the nearest
    ({!Wooloo_push}), unless it is ahead in the player's lane on the way north,
    which the walk pushes itself; a herd that keeps to one side pushes wool
    beyond its lanes toward it ({!Wooloo_side}). With nothing to chase, the step
    walks the sweep ({!Wooloo_sweep}) toward its goal. Targets that do not move
    are ignored for a while, and a chase without progress waits for the sweep's
    next goal ({!Wooloo_progress}). While the count board says Wooloo are left,
    a sweep that saw none, or a long while without the board gaining, sends the
    herd back to the pen's south end to sweep again ({!Wooloo_search}).

    {b The end.} The board reading 20/20 ends the pen, and so does the cutscene
    of the bales falling. The bales missing ({!Wooloo_pen_end}) end it only
    while the board does not say Wooloo are left, and a sweep that saw no wool
    only when the bales were never seen either. Any other screen that is not the
    field (a trainer's challenge, a dialog) is cleared ([clear_screen]) and the
    herd sweeps again from where it stands. *)

type look = {
  on_field : bool;
      (** The frame is the field the player herds on: no dialog, fade or battle.
      *)
  wool : Swsh_readers.Wooloo_flock.blob list;
      (** The wool in the pen: not at the mat. *)
  landed : int;  (** Wool blobs at the mat, for the log. *)
  player : Wooloo_push.point option;  (** The player's shirt, if found. *)
  pen : Wooloo_pen_end.sight;
      (** The bales ({!Swsh_readers.Hay_bales}) and whether the mat is near. *)
  mat_behind : bool;
      (** The last pen's mat is in view south of the player: the pen's south
          edge. *)
}
(** One frame, as the herd reads it. *)

type held = {
  moved_ms : float;  (** How long the player moved during the hold. *)
  stalled : bool;  (** Whether motion flow saw the player stop. *)
}
(** How a hold went. *)

type game_steps = {
  look : unit -> look;  (** Read a fresh frame. *)
  hold :
    heading_deg:float -> hold_ms:int -> (held, Engine_run.Failure.cause) result;
      (** Hold the left stick toward a heading (clockwise from screen up) for
          that long, letting go early when the player stops (a wall) or the
          field gives way. *)
  wait : int -> unit;  (** Wait that many ms. *)
  clear_screen : unit -> (unit, Engine_run.Failure.cause) result;
      (** Clear a dialog, cutscene or battle back to free control. *)
  now : unit -> float;  (** The clock, in ms. *)
  log : string -> unit;  (** Log progress lines. *)
  read_board : unit -> Swsh_readers.Wooloo_board.count option;
      (** Read the pen's count board, when it is in view and reads. *)
}
(** What herding reads and does in the game. *)

type summary = {
  steps : int;  (** Steps taken. *)
  pushes : int;  (** How many of them pushed. *)
  sweeps : int;  (** Sweeps started. *)
  cleared : int;  (** Screens cleared on the way. *)
  elapsed_ms : float;  (** From the first look to the end. *)
}
(** How a herd went, for the pen's milestone line. *)

type limits = {
  lanes : int;  (** Lanes a sweep walks. *)
  stall_steps : int;
      (** Chase steps without progress before the chase waits for the sweep's
          next goal. *)
  max_sweeps : int;
      (** Sweeps in a row without progress before the herd fails [herd_stalled].
      *)
  max_steps : int;  (** Steps before the herd fails [herd_out_of_steps]. *)
}
(** How long a herd keeps at it. *)

val limits : limits
(** 4 lanes, 15 chase steps, 3 sweeps and 600 steps. *)

val run :
  ?limits:limits ->
  game_steps ->
  Swsh_rules.herd ->
  (summary, Engine_run.Failure.cause) result
(** Herds until the pen ends. Fails [herd_no_field] if the field does not show
    within 5 s (at the start, or after a cleared screen), and after [limits]
    fails [herd_stalled] or [herd_out_of_steps]; a failure to clear a screen is
    its own. Logs every step, every sweep and the end. *)
