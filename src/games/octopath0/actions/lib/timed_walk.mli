(** A walk played by time: the left stick and the held buttons of a recorded
    hand drive, leg by leg. It starts and ends standing still at a known spot;
    nothing is read on the way, so the caller checks where it ended. *)

type leg = {
  ms : int;  (** How long the leg lasts. *)
  stick : Wire.stick;  (** The left stick's tilt, +x right and +y up. *)
  buttons : Wire.button list;  (** The buttons held with it. *)
}
(** One stretch of the walk. *)

val parse : string -> (leg list, string) result
(** A walk file's text: per line [ms], the stick's x and y and the buttons,
    apart by tabs; lines starting with [#] are comments. *)

val load : string -> (leg list, string) result
(** {!parse} of the walk file of that name in the game's assets. *)

val commands : leg list -> Wire.command list
(** The legs as one unbroken batch. *)

val duration_ms : leg list -> int
(** How long the walk takes. *)
