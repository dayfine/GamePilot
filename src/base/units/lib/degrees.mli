(** An angle in degrees: a heading, or a turn from one heading to another. The
    compiler keeps it apart from radians and other plain numbers; [(t :> float)]
    is the plain number. *)

type t = private float
(** So many degrees. A heading may be any number of turns round. *)

val of_float : float -> t
(** A plain number that counts degrees. *)

val turn : from:t -> to_:t -> t
(** The shorter turn from one heading to the other, above -180 and up to 180:
    half a turn is 180, never -180. *)

val apart : t -> t -> t
(** How far two headings are from each other, 0 to 180, whichever comes first.
*)
