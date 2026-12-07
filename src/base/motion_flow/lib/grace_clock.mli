(** Frame clock with a startup grace period.

    Frames within [grace_ms] of a leg's first frame report {!Grace}; later
    frames report {!Elapsed} with the frame-clock delta since the previous
    frame, clamped so grace time never leaks into the first active interval. *)

type t
(** Immutable clock state for one leg. *)

(** Result of advancing the clock to a new frame timestamp. *)
type tick =
  | Grace  (** Frame arrived before [grace_ms] elapsed from the first frame. *)
  | Elapsed of float
      (** Post-grace frame-clock interval in ms, clamped to at least [0.0] and
          excluding any portion spent inside the grace window. *)

val create : grace_ms:float -> t
(** A fresh clock with startup grace window [grace_ms] and no frames seen yet.
*)

val reset : t -> t
(** Clears the clock's start and previous timestamps, keeping its [grace_ms]. *)

val step : t -> t_ms:float -> t * tick
(** Advances the clock to daemon timestamp [t_ms] and returns the updated clock
    together with its {!tick}. *)
