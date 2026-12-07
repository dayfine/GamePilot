(** Reader: the Run prompt of a wild battle, its minus button at the left of the
    screen. Ported from PokemonLZA_RunFromBattleDetector.cpp: a
    {!Button_detector} match of the minus button. The fork has no test picture
    of it: its threshold is unchecked here on a console frame. *)

val probes : picture:Wire.box -> assets:Blob_assets.t -> Wire.probe_spec list
(** The probe, for a game picture at [picture] in the frame. *)

val shown : Effects.measurements -> bool
(** The minus button shows; [false] when the probe is missing. *)
