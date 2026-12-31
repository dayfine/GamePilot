(** Where a leg's landmark leads ({!Sv_rules.Route_legs}), by the pictures it
    shows in. GamePilot's own. *)

val toward :
  Sv_rules.Route_legs.leg ->
  sight:(string -> Way_shown.sight option) ->
  float option
(** The same as {!in_picture}, by where each landmark is known to be. *)

val in_picture : Sv_rules.Route_legs.leg -> Way_shown.t -> float option
(** The heading to the middle of what the leg runs to, or to the open side of
    what it runs past; [None] when it is not in view. *)

val middle : float list -> float option
(** The middle one of these headings, wherever the circle is cut. *)
