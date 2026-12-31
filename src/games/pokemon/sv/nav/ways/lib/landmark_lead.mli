(** Where a leg's landmark, or the ground it ends on, leads
    ({!Sv_rules.Route_legs}), by the pictures it shows in. GamePilot's own. *)

val toward :
  Sv_rules.Route_legs.leg ->
  sight:(string -> Way_shown.sight option) ->
  float option
(** The same as {!in_picture}, by where each landmark is known to be; [None] for
    a leg that names none. *)

val in_picture : Sv_rules.Route_legs.leg -> Way_shown.t -> float option
(** The heading to the middle of what the leg runs to, or to the open side of
    what it runs past; [None] when it is not in view. A leg led to grass runs to
    the grass it sees from bare ground. *)

val is_led_to_grass : Sv_rules.Route_legs.leg -> bool
(** The leg ends on grass, and names nothing to run to and nothing beside it. *)

val middle : float list -> float option
(** The middle one of these headings, wherever the circle is cut. *)
