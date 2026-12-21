(** Reader: a Switch system error over a dimmed HOME ("Error Code: 2137-8028 A
    server communication error has occurred."), its Close button highlighted and
    Details beside it. Not a port: the fork's
    NintendoSwitch_FailedToConnectDetector.cpp reads a failed-to-connect screen
    whose Close button lies elsewhere and misses this dialog (its button box
    reads the cyan outline, not black). Its top and bottom boxes are kept here:
    HOME's dark, flat background above and below the dialog. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The four probes {!shown} needs, for a game picture at [picture] in the frame
    (the [hello]'s viewport). *)

val shown : Effects.measurements -> bool
(** The dialog is up: the button row's cyan outline along the Close button's top
    edge and not along Details', over a dark flat background one colour above
    and below the dialog. [false] when a probe is missing. *)
