(** Sword and Shield, Turffield's Gym mission: herd one pen's Wooloo north onto
    its mat. Every step looks at a frame, then makes one short hold: a chase of
    the nearest wool ({!Wooloo_push}), or with none to chase a step of the sweep
    ({!Wooloo_sweep}). The pen ends when the count board reads 20/20 or the
    bales fall ({!Wooloo_pen_end}); while the board says Wooloo are left, the
    herd searches for them ({!Wooloo_search}). A trainer's challenge or dialog
    is cleared and the herd sweeps again. New code, no fork counterpart. *)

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
