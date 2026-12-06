(** Sword and Shield, Turffield's Gym mission: herd one pen's Wooloo north onto
    its mat. Each step looks at a frame, picks the Wooloo nearest the player and
    makes {!Wooloo_push.move_toward}'s move. When the 20th Wooloo lands the
    bales fall in a cutscene that takes control away; that ends the herd. Ported
    from the hand prototype that herded the first pen on the console, with what
    its runs showed it lacked: a search when no Wooloo is in view, a blacklist
    for targets that do not move, an end on lost control, and a stall limit. New
    code, no fork counterpart.

    {b The end.} A frame that is not the field (a dialog, a fade, a battle) ends
    the herd at once: any dialog while herding counts. So does a failed control
    check, made when no Wooloo is in view and when a target is blacklisted,
    since the cutscene can show the field with no dialog.

    {b Search.} With no target in view (none, or only blobs cut at an edge), the
    player checks control and backs off south 2.5 s, then sweeps west 1.5 s,
    then east 3 s, and starts over.

    {b Blacklist.} The camera follows the player, so a target at the same spot
    on screen step after step has not moved relative to the player: the bucket
    at the south wall, the count board. After 4 such steps its spot is ignored
    for 15 steps.

    {b Progress.} A step makes progress when the target of the last push is no
    longer at its spot (it rolled away), or fewer wool blobs are in view than on
    any frame before that showed some. Screen rows do not say which part of the
    pen a sheep is in (the camera moves) and the reader does not tell the mat
    apart, so these are what a frame can say. [stall_steps] steps without
    progress fail [herd_stalled]. *)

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
  wait : int -> unit;  (** Wait that many ms. *)
  in_control : unit -> bool;
      (** Whether the player still has control (the X menu opens and closes). *)
  now : unit -> float;  (** The clock, in ms. *)
  log : string -> unit;  (** Log progress lines. *)
}
(** What herding reads and does in the game. *)

type summary = {
  steps : int;  (** Steps taken. *)
  pushes : int;  (** How many of them pushed. *)
  elapsed_ms : float;  (** From the first look to the end. *)
}
(** How a herd went, for the pen's milestone line. *)

val run :
  game_steps -> Swsh_rules.herd -> (summary, Engine_run.Failure.cause) result
(** Herds until the field gives way. Fails [herd_no_field] if the first frame is
    not the field, [herd_stalled] after [stall_steps] steps without progress,
    [herd_out_of_steps] after [max_steps] steps. Logs every step's frame,
    target, move and look and move times, and a closing line with the step count
    and time. *)
