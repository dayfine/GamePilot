(** A point on a screen frame, in pixels, [y] down the screen, and the nearest
    of several things that have one. *)

type t = { x : float; y : float }
(** A point, in pixels from the frame's top left. *)

val distance : t -> t -> float
(** Straight-line distance in pixels. *)

val nearest : centre:('a -> t) -> t -> 'a list -> 'a option
(** The item whose centre is nearest the point; the first of equals. [None] for
    no items. *)
