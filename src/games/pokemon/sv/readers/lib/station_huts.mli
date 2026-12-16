(** Area Zero's Research Station 1 seen from afar: the blue stripes of its three
    huts' walls, by colour (GamePilot's own; the fork finds the station with its
    Area Zero object model). Read with the camera about level, the huts in the
    top of the frame. A walk keeps the camera on them while it runs down from
    the ledge ({!Sv_rules.Walk_args.t}'s [follow]). Its test frames are still to
    come. *)

val template : string
(** The landmark template this reader stands in for: a plan's [follow] that
    names it is read by colour, since a template match loses the huts as they
    grow. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The stripe colour counted in the top of the frame. *)

val centre_x : Effects.measurements -> int option
(** The x of the huts' middle, native pixels; [None] with too few stripe pixels
    in the top of the frame. *)
