(** Reader: the autosave badge's pencil shows at the top right, in any language
    (the screen's autosave reading): the icon's box white and dim cyan, the
    strips around it clear. Ported from PokemonLZA_AutosaveDetector.cpp. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The probes {!shown} needs, for a game picture at [picture] in the frame. *)

val shown : Effects.measurements -> bool
(** The icon shows at some place. [false] when a probe is missing. *)
