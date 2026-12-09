(** A walk's ["end": "orthworm_in_sight"] ({!Sv_rules.Walk_args.until}): after
    the path, frames are read for up to 3 s, and Orthworm counts as in sight
    once 2 in a row show it ({!Sv_readers.Orthworm_in_sight}). Without that the
    walk fails, so a missed chase (05.17-orthworm-chase) never saves.
    GamePilot's own check: the fork's Orthworm checkpoint checks nothing. *)

type game_steps = {
  read_orthworm : unit -> bool;
      (** {!Sv_readers.Orthworm_in_sight.shown} on a fresh frame. *)
  now : unit -> float;  (** Milliseconds. *)
  failed : string -> string -> Engine_run.Failure.cause;
      (** The walk's failure: its code, then the message. *)
  log : string -> unit;
}
(** What the check reads. *)

val until_in_sight : game_steps -> (unit, Engine_run.Failure.cause) result
(** [Ok] once Orthworm shows on 2 frames in a row within 3 s; else the walk's
    [walk_no_end]. *)
