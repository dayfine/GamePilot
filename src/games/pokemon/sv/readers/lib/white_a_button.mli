(** Reader: the white A button that closes a received item's card (the Rotom
    Phone's "NEW" card, console A, English, 2026-11-30, 1080p), the fork's
    WhiteButtonWatcher for BUTTON_A
    (Inference/PokemonSV_WhiteButtonDetector.cpp) as a template: the button's
    white circle (x 1399 to 1430, y 909 to 940) on the card's dark blue, cut as
    {!template}, searched in x 1340 to 1480, y 860 to 980 with ink every channel
    200 up. On console A's frames (and with their colours shifted) it scores
    0.011 at most on the card and 0.243 at least on any other. *)

val template : string
(** The template from the repo root,
    ["src/games/pokemon/sv/assets/dialog/white-a.png"]. *)

val probes :
  picture:Wire.box -> template:Effects.template_hash -> Wire.probe_spec list
(** The button's search. *)

val shown : Effects.measurements -> bool
(** The button: the search scoring 0.1 or less. *)
