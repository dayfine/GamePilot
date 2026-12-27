(** One correction of a walk under way: none for a small error, and no more at a
    time than the walk can take. GamePilot's own. *)

type t = {
  least : float;  (** an error smaller than this is left *)
  most : float;  (** one step makes good so much of a larger error *)
}
(** Of an error to either side, in its own unit. *)

val toward : t -> float -> float
(** The step for this error, to the error's own side. *)
