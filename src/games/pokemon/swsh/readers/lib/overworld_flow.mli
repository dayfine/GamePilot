(** Overworld ground-band optical-flow probe for Sword and Shield.

    Subscribes [core.motion_flow@1] over a wide ground/scene band with a 3x2
    grid so median aggregation rejects the centered player avatar and localized
    NPCs/Wooloo, and uses a 60 ms [min_dt_ms] stride because SwSh renders at 30
    fps while capture runs at 60 fps. *)

val probe_id : string
(** Wire probe identifier (["swsh.overworld_flow"]). *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Ground-band [core.motion_flow@1] probe across [picture]. *)

val raw : Effects.measurements -> Wire.Motion_flow.t option
(** Extracts the raw [core.motion_flow@1] reading from a frame, if present. *)

val read : r_min:float -> Effects.measurements -> Motion_flow.Reader.reading
(** Extracts and validates the frame's motion-flow reading against [r_min]. *)
