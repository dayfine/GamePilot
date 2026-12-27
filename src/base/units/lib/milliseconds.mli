(** Time in milliseconds, for a clock's reading or a length of time held as a
    fraction. The compiler keeps it apart from seconds, distances and other
    plain numbers.

    Two of them compare with [<], [>=] and the like; [(t :> float)] is the plain
    number. *)

type t = private float
(** So many milliseconds. *)

val of_float : float -> t
(** A plain number that counts milliseconds. *)

val of_int : int -> t
(** The same, from a whole number. *)

val of_seconds : float -> t
(** Seconds as milliseconds. *)

val in_seconds : t -> float
(** Milliseconds as seconds. *)

val ( + ) : t -> t -> t
(** The two together. *)

val ( - ) : t -> t -> t
(** The time from the second to the first. *)
