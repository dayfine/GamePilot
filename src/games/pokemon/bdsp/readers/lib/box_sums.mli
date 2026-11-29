(** Sums over every [w] x [h] window of a map of values (a summed-area table):
    where a change or a score is largest over a template-sized window. *)

type t
(** The table of one map. *)

val make : width:int -> height:int -> float array -> t
(** The table of a [width] x [height] map, row by row. *)

val sum : t -> x:int -> y:int -> w:int -> h:int -> float
(** The sum over the window at [(x, y)]; it must lie inside the map. *)

val best : t -> w:int -> h:int -> (float * int * int) option
(** The largest window sum and its top-left corner; [None] when the window does
    not fit. *)
