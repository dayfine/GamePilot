(** Which box a PC deposit stores in, and the turns of "Deposit in which BOX?"
    that reach it, counted from the box the chooser is on: the first box with
    room, or the first with room of the boxes named. Pure. GamePilot's own: the
    fork names one box. *)

type t
(** The boxes left to try and the turns to the one in use. *)

(** One turn of the chooser. *)
type turn =
  | Turn_left  (** LEFT: the box before. *)
  | Turn_right  (** RIGHT: the box after. *)

val start : int list -> t
(** The boxes to try, in order (each 1..14); [[]]: every box, from Box 1. The
    chooser opens on Box 1 in a new PC session (pokefirered
    InitStartingPosData), then on the box last stored in. *)

val turn : t -> (t * turn) option
(** The next turn to the box in use; [None] when the chooser is on it. *)

val full : t -> (t, string) result
(** The box in use is full: on to the next one, or why there is none. *)
