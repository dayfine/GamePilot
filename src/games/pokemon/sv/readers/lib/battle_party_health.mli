(** Reader: which members on SV's battle party screen (the send-in list) can
    still battle, by the left end of each row's HP bar (console A, Violet,
    2026-12-05, 1080p, the welcome double battle at Blueberry Academy). A member
    with HP left shows the bar's fill there, green, yellow or red; a fainted one
    shows the empty bar, dark navy on its card (25, 51, 78) or olive on the
    highlighted card (83, 86, 51). Rows are 126 pixels apart from the first bar
    at y 238. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** A strip at the left end of each of the six rows' HP bars (x 106 to 114). *)

val able : Effects.measurements -> int -> bool
(** Row [slot]'s bar shows HP left: a strongly coloured fill, its brightest
    channel at least 150 and 100 over its dimmest. [false] for an empty bar, a
    missing row or no reading. *)

val pick : Effects.measurements -> bench:int -> preferred:int -> int option
(** The member to send in: [preferred] when it is on the bench (row [bench] or
    later) and {!able}, else the first able bench row; [None] when no bench row
    reads able, a bench past the last row included. *)
