(** A frame newer than the inputs sent before the read, else the latest one:
    what a live screen read waits for, so a press's effect shows. Moved out of
    PLZA's live story screen for the second game's new game. *)

val wait_ms : int
(** How long a newer frame is waited for (500 ms). *)

val read : unit -> Effects.measurements option
(** The first frame stamped after now, within {!wait_ms}, else the latest frame
    ([None] before the first). *)
