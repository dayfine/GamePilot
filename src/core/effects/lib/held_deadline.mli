(** How a hold moves a time limit ({!Effects.outside_time_limit}). *)

val after_hold :
  held:bool -> float -> float list * float option -> float list * float option
(** The open holds' starts and the deadline, after a hold opens ([held]) or
    closes at the given time: the deadline moves on by the whole time held. *)
