(** Reader: the eye on a wild Pokemon's alert bar at the top of the screen,
    matched to the eye's template (AlertEye-Template.png) in the bar's box or,
    as the bar first shows, the bigger eye's. Ported from
    PokemonLZA_AlertEyeDetector.cpp.

    Where it differs: the fork also keeps where the eye was; this says only
    whether it shows. *)

val probes : picture:Wire.box -> assets:Blob_assets.t -> Wire.probe_spec list
(** The probes, for a game picture at [picture] in the frame: one per box. *)

val shown : Effects.measurements -> bool
(** The eye shows in either box; [false] when the probes are missing. *)
