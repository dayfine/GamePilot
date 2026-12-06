(** A train station's 3-row destination menu, row 0 selected: Wedgehurst
    Station's DLC staff ("Armor Station" / "Crown Tundra Station" / "Never
    mind") or Crown Tundra Station's ticket gate ("Wedgehurst Station" / "Wild
    Area Station" / "Quit").

    Row 1 is told from a 2-row card by ink inside the right-hand text span
    ([x=1410..1535] at 1920x1080), where both row-1 labels extend past the
    shorter labels. Shorter translations in non-English UIs may need a wider or
    locale-specific span. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Probes for the Wedgehurst Station destination choice card on [picture]. *)

val shown : Effects.measurements -> bool
(** [shown m] is [true] when a 3-row destination menu is on screen, row 0
    selected. *)
