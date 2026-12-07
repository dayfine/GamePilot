(** Sword and Shield, Turffield's Gym mission: herd one pen's Wooloo north onto
    its mat. New code, no fork counterpart.

    {b Look, move, look.} Every step looks at a frame, then makes one short
    hold. Wool that moved since the last look is logged ({!Wooloo_track}). When
    wool in the pen is in view, the step chases the nearest
    ({!Wooloo_push.move_toward}: close in on it when far, approach from below,
    push north, settle briefly and push again, staying right behind it), unless
    it is close ahead in the player's lane on the way north, which the walk
    pushes itself. Every step logs the distance to the nearest wool. A herd that
    keeps to one side ([side]) first walks to its wall, and pushes wool beyond
    its lanes sideways toward it ({!Wooloo_side}). With nothing to chase, the
    step walks the sweep ({!Wooloo_sweep}) a short way toward its goal, from
    where the chase left the player. Targets that do not move are ignored for a
    while, and after [stall_steps] chase steps without progress the herd stops
    chasing until the sweep's next goal ({!Wooloo_progress}). A sweep that saw
    no wool, or 60 steps without the count board gaining, sends the herd to the
    pen's south end (not chasing on the way) to sweep again while the board says
    Wooloo are left ({!Wooloo_search}).

    {b The end.} The pen is done when its bales have fallen ({!Wooloo_pen_end}):
    a look at the cutscene of their fall (even off the field) ends it at once;
    otherwise, once seen, they are missing with the mat near, or missing for
    many looks north, unless the count board says Wooloo are left. The board
    reading 20/20 ends it too. Only a herd that never saw the bales, and whose
    board does not say Wooloo are left, ends on a sweep that saw no wool in the
    pen (wool at the mat does not count; nor does a target it then ignored as
    unmoving). Any other screen that is not the field (a trainer's challenge, a
    dialog) is cleared ([clear_screen], as a walk clears a battle) and the herd
    sweeps again from where it stands. [max_sweeps] sweeps in a row without
    progress fail [herd_stalled]. *)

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

val run :
  game_steps -> Swsh_rules.herd -> (summary, Engine_run.Failure.cause) result
(** Herds until the pen's bales fall (or, if it never saw them, until a sweep
    finds the pen empty). Fails [herd_no_field] if the field does not show
    within 5 s (at the start, or after a cleared screen), [herd_stalled] after
    [max_sweeps] sweeps without progress, and [herd_out_of_steps] after
    [max_steps] steps; a failure to clear a screen is its own. Logs every step
    (where the sweep is, the wool in the pen and at the mat, which wool moved,
    the move, look and move times and how long the player moved), a line per
    goal with its time, a line per lane and sweep with its time and the wool in
    the pen at its start and end, and a closing line with the counts and time.
*)
