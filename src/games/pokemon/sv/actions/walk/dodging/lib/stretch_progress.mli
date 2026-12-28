(** How far a wide-gap walk is along the stretch of moves it runs, and the run
    past their end that finishes a detour. GamePilot's own. *)

type t = private {
  parts : Walk_stands.t;  (** its runs, and the stands after them *)
  played_ms : int;  (** the runs' ms played before the batch *)
  tail : bool;  (** the batch is the run past their end *)
  tail_left : int;  (** ms the walk may still run past it *)
  ends_facing : float;
      (** the camera's heading on the plane at the end of the moves *)
}
(** A stretch as it runs. *)

val max_tail_ms : int
(** How long a walk may run past the end of its moves in all, to finish a
    detour. *)

val min_tail_ms : int
(** A run past the end shorter than this is not worth new sticks. *)

val start : Walk_stands.t -> ends_facing:float -> t
(** Nothing played. *)

val batch_begins : t -> hold_ms:int -> t
(** With this much of the runs, or of the tail, left. *)

val into_tail : t -> ms:int -> t
(** The runs are over: [ms] more to finish the detour, taken from [tail_left],
    which the caller keeps to. *)

val onto_stands : t -> t
(** The line has ended: the stands are run in the place of the runs. *)

val along : t -> ends_facing:float -> t
(** What is left of the moves runs along a new line. *)

val ms_left : hold_ms:int -> tail:bool -> deg:float -> ms:float -> int
(** Of [hold_ms] of moves, those left after sticks turned by [deg] were held for
    [ms]. Turned off its line a walk gets on along it more slowly
    ({!Sv_avoid.Line_place.progress}); a [tail] goes by the clock. *)
