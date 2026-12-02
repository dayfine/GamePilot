(** Wedgehurst Station DLC destination choice menu ("Armor Station" / "Crown
    Tundra Station" / "Never mind").

    Used as the acceptance check for SwSh DLC unlock: confirms the 3-row
    destination card is shown with "Crown Tundra Station" present on row 1. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Probes for the Wedgehurst Station destination choice card on [picture]. *)

val shown : Effects.measurements -> bool
(** [shown m] is [true] when the 3-row DLC destination menu containing "Crown
    Tundra Station" is visible on screen. *)
