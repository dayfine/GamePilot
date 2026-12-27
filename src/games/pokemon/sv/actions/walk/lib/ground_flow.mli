(** The two ground bands {!Sv_avoid.Visual_stall} judges, read from the picture:
    a [core.motion_flow@1] probe left and one right of the player sprite.
    GamePilot's own. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Left and right lower-ground [core.motion_flow@1] probes; [picture] is the
    game's picture in the frame. *)

val bands : Effects.measurements -> Sv_avoid.Visual_stall.bands
(** The frame's readings; none of a probe that has not compared two pictures
    yet. *)
