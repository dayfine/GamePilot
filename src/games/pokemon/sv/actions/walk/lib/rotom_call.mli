(** A Rotom Phone call that interrupted a ride: a dialog with no battle menu by
    {!Walk_wild_battle}'s deadline. B goes through it (A could take an answer)
    until the overworld is back. *)

type game_steps = {
  read_overworld : unit -> bool;  (** {!Sv_readers.Overworld.shown}. *)
  submit : Wire.command list -> unit;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}
(** What going through the call reads and does in the game. *)

val clear :
  game_steps -> (Sv_actions.Walk_interrupt.t, Engine_run.Failure.cause) result
(** B until the overworld shows: [Battle_over]; [call_not_over] after 60 s. *)
