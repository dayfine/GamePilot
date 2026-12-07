(** What the checkpoint before a plan promised, as needs for the plan's
    pre-flight ({!Plan_needs}): its party, money and bag counts. [None]: no
    checkpoint before it, so nothing promised. *)

val party : Pokemon_engine.Postconditions.t option -> Need.t list
(** The party in order, or the members and slots it includes. *)

val money : Pokemon_engine.Postconditions.t option -> Need.t list
(** The money range. *)

val items : Pokemon_engine.Postconditions.t option -> Need.t list
(** Each exact count or floor; a gain says nothing of the save's count. *)
