(** How long a walk waits, looks ahead and trusts a picture, for a loop as late
    as its own ({!Loop_delays}). The limits lean on each other, so they stand in
    one place. GamePilot's own. *)

type t = private {
  turn_ahead_s : float;
      (** a dodge's turn is asked for this much ahead: the old sticks run on for
          most of it, and a picture comes in the rest *)
  ahead_ms : float;
      (** from what is known to the start of the way laid by it *)
  latest_ms : float;  (** a way later than this after its start is dropped *)
  taken_by_ms : float;
      (** no other way is laid until so long after one's start. Above
          [latest_ms]: by then it is taken or dropped, and one laid sooner would
          take its place, so that none ever began. *)
  oldest_ms : float;  (** no way starts later than this after its picture *)
  oldest_taken_ms : float;
      (** a way whose picture is older is dropped. Above [oldest_ms] and
          [latest_ms] together: the oldest way laid may still be late. *)
  on_one_picture_ms : float;
      (** no way lasts longer than this after its picture. Above
          [oldest_taken_ms] and a swap of less than 500 ms: a way taken has
          sticks left to run. *)
  runs_out_ms : float;
      (** with less left to run, the walk is led on: time for a way's start, for
          it to be late and for the swap *)
}
(** The limits of one walk. *)

val of_delays : Loop_delays.t -> t
(** Those for a loop this late. *)
