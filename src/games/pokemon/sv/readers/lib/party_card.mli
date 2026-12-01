(** Reader: the main menu's lead party card highlighted, the yellow card at the
    menu's left (console A, English, 2026-11-30, 1080p: the menu opened after
    the starter with the cursor on the party). A strip right of the Pokémon's
    name (x 250 to 330, y 175 to 200) reads yellow, about (246, 202, 0). *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The strip's colour. *)

val lead_lit : Effects.measurements -> bool
(** The lead card highlighted ({!Menu_colors.yellow}, solid). *)
