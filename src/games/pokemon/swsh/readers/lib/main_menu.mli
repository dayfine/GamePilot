(** Sword and Shield's X main menu: the solid red diagonal background above the
    icon rows. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The colour-stats probe on the red top band of the X menu. *)

val shown : Effects.measurements -> bool
(** [true] when the X main menu is on screen. *)
