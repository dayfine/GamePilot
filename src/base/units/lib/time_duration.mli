(** A length of time. What it is held in is not to be seen: each unit has its
    own way in and out, and a further unit is one more pair. The compiler keeps
    it apart from distances and other plain numbers. A clock's reading can be
    held as the time since that clock's start.

    Two of them compare with [<], [>=] and the like. *)

type t
(** So long. *)

val of_ms : float -> t
(** From milliseconds. *)

val in_ms : t -> float
(** As milliseconds. *)

val of_whole_ms : int -> t
(** From a whole number of milliseconds. *)

val of_seconds : float -> t
(** From seconds. *)

val in_seconds : t -> float
(** As seconds. *)

val ( + ) : t -> t -> t
(** The two together. *)

val ( - ) : t -> t -> t
(** The first without the second: for two readings of a clock, the time from the
    second to the first. *)
