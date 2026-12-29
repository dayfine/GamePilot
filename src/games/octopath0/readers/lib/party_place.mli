(** The eight places of a party: four rows, each with a front and a back. *)

(** The column of the party a member stands in. *)
type side =
  | Front  (** The left column, who fights. *)
  | Back  (** The right column, who waits behind the front. *)

type t = { row : int; side : side }
(** A place; [row] is 0 to 3 from the top. *)

val all : t list
(** The eight places, front then back, row by row. *)

val text : t -> string
(** ["row 3 back"], counted from 1. *)
