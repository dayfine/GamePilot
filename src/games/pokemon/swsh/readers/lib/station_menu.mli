(** Wedgehurst Station DLC destination choice menu ("Armor Station" / "Crown
    Tundra Station" / "Never mind").

    Used as the acceptance check for SwSh DLC unlock: confirms the 3-row
    destination card is shown with "Crown Tundra Station" present on row 1.

    Language note: row 1 is distinguished from the 2-row "Armor Station" /
    "Never mind" card by sampling ink inside the right-hand text span
    ([x=1410..1535] at 1920x1080) where the English label "Crown Tundra Station"
    extends past "Never mind". Shorter translations of "Crown Tundra Station" in
    non-English UIs may need a wider or locale-specific span. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Probes for the Wedgehurst Station destination choice card on [picture]. *)

val shown : Effects.measurements -> bool
(** [shown m] is [true] when the 3-row DLC destination menu containing "Crown
    Tundra Station" is visible on screen. *)
