(** Sword and Shield, Turffield's Gym mission: herd one pen's Wooloo north onto
    its mat. When the 20th Wooloo lands the bales fall in a cutscene that takes
    control away; that ends the herd. New code, no fork counterpart.

    {b Sweep first.} A Wooloo rolls ahead of the player, so the herd first walks
    the pen's lanes ({!Wooloo_sweep}) from the row it starts on, the pen's south
    edge: west to the wall, then up each lane until a wall and back down for as
    long as that took, west to east ([south_wall]: from the pen's south wall
    instead, for a pen closed to the south).

    {b Then chase.} Each step looks at a frame, picks the Wooloo nearest the
    player and makes {!Wooloo_push.move_toward}'s move, ignoring targets that do
    not move ({!Wooloo_progress}).

    {b Go back for the missed ones.} When no Wooloo is in view, or after
    [stall_steps] chase steps without progress, the herd sweeps again, every
    other sweep half a lane east. A sweep after the first finds the start row
    again (north by the west wall, then back south as far as the first lane
    went), looks from there before its lanes (the camera faces north, so most of
    the pen is in view) and chases what it sees, once in a row. [max_sweeps]
    sweeps without progress fail [herd_stalled].

    {b The end.} A frame that is not the field (a dialog, a fade, a battle) ends
    the herd at once: any dialog while herding counts. So does a failed control
    check, made when no Wooloo is in view and when a target is blacklisted,
    since the cutscene can show the field with no dialog. *)

type look = {
  on_field : bool;
      (** The frame is the field the player herds on: no dialog, fade or battle.
      *)
  wool : Swsh_readers.Wooloo_flock.blob list;  (** The frame's wool blobs. *)
  player : Wooloo_push.point option;  (** The player's shirt, if found. *)
}
(** One frame, as the herd reads it. *)

type game_steps = {
  look : unit -> look;  (** Read a fresh frame. *)
  hold :
    heading_deg:float -> hold_ms:int -> (unit, Engine_run.Failure.cause) result;
      (** Hold the left stick toward a heading (clockwise from screen up) for
          that long, letting go early if the field gives way. *)
  walk_to_wall :
    heading_deg:float -> max_ms:int -> (unit, Engine_run.Failure.cause) result;
      (** Walk toward a heading until a wall stops the player (a motion-flow
          stall) or [max_ms] runs out; a screen that leaves the field ends it
          too, for the next look to see. *)
  wait : int -> unit;  (** Wait that many ms. *)
  in_control : unit -> bool;
      (** Whether the player still has control (the X menu opens and closes). *)
  now : unit -> float;  (** The clock, in ms. *)
  log : string -> unit;  (** Log progress lines. *)
}
(** What herding reads and does in the game. *)

type summary = {
  steps : int;  (** Chase steps taken. *)
  pushes : int;  (** How many of them pushed. *)
  sweeps : int;  (** Sweeps started. *)
  elapsed_ms : float;  (** From the first look to the end. *)
}
(** How a herd went, for the pen's milestone line. *)

val run :
  game_steps -> Swsh_rules.herd -> (summary, Engine_run.Failure.cause) result
(** Herds until the field gives way. Fails [herd_no_field] if the field does not
    show within 5 s (the X menu's fade from the save's control check),
    [herd_stalled] after [max_sweeps] sweeps without progress, and
    [herd_out_of_steps] after [max_steps] chase steps. Logs every chase step's
    frame, target, move and look and move times, a line per sweep leg with how
    long it took, a line per lane and per sweep with its time and the wool in
    view at its start and end, and a closing line with the counts and time. *)
