(** Reader: the party bar's D-pad marker (up over the Pokémon sent out next,
    down under one sent out) under one of its six slots: {!Button_detector}
    matches of D-pad up and down and their black insides. Ported from
    PokemonLZA_OverworldPartySelectionDetector.cpp; unlike the empty last slot,
    it still shows when the bar collapses to its lead icon.

    Where it differs: the fork keeps which slot shows each marker; this says
    whether any does ({!shown}) and which slot shows the down one
    ({!down_slot}). *)

val probes : picture:Wire.box -> assets:Blob_assets.t -> Wire.probe_spec list
(** The probes, for a game picture at [picture] in the frame: 24, four templates
    over six slots. *)

val shown : Effects.measurements -> bool
(** A marker shows under some slot; [false] when the probes are missing. *)

val down_slot : Effects.measurements -> int option
(** The first slot showing the D-pad down marker (its button or its inside): the
    Pokémon sent out (the fork's D-pad down slot). *)
