(** The Switch system keyboard's keys in either system theme: its background
    follows the console's theme, black (dark grey keys) or white (light grey
    keys), so a keyboard reader counts either. Shared by {!Code_keyboard} (the
    full keyboard) and {!Number_keyboard} (its number pad). The greys are the
    fork's NintendoSwitch_SystemKeyboardDetector.cpp dark keys and console B's
    light name keyboards (2026-11-25: keys 236 and 245, gaps 221). *)

val probes : prefix:string -> box:Wire.box -> Wire.probe_spec list
(** Two [core.line_shares@1] probes over [box], every frame:
    [<prefix>.keys_dark] counts the dark theme's grey (each channel 41 to 134,
    within 15 of each other), [<prefix>.keys_light] the light theme's (201 to
    249, as neutral). *)

val keys_shown : prefix:string -> Effects.measurements -> bool
(** Most of the box (over 0.55 of it, averaged over its rows) is one theme's
    grey, by the probes {!probes} made with [prefix]. *)
