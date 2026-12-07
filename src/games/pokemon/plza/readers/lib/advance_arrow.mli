(** Reader: the advance chevron at the bottom right of a dialogue box or of
    boxless subtitles (the screen's [advance_arrow] reading): a white or dark
    blob of the chevron's shape. Ported from PokemonLZA_StoryDialogDetector.cpp.

    Where it differs, for a capture a tenth dimmer: a third, dimmer white range,
    and an overlap of 0.51 at least, not 0.45 (the fork's own notes put chevrons
    at 0.51 up, the closest other shape at 0.48). *)

val probes : picture:Wire.box -> assets:Blob_assets.t -> Wire.probe_spec list
(** The probe {!shown} needs, for a game picture at [picture] in the frame. *)

val shown : Effects.measurements -> bool
(** A blob passes every test. [false] when the probe is missing. *)
