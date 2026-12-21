(** Reader: the dialog HOME shows while a launch checks the game's license
    online ("The software will be started using the online license.", a spinner
    and a highlighted Cancel), centred over a dimmed HOME. Ported from the
    fork's NintendoSwitch_CheckOnlineDetector.cpp with its boxes (converted to
    the game picture, {!Picture_box}) and thresholds, but for the dark
    background's limit (see the .ml). *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The six probes {!shown} needs, for a game picture at [picture] in the frame
    (the [hello]'s viewport). *)

val shown : Effects.measurements -> bool
(** The dialog is up: two flat strips across it one colour (white or grey), the
    HOME above and below it one flat background colour, and detail at its left
    (the tile row) and in HOME's bottom buttons. [false] when a probe is
    missing. *)
