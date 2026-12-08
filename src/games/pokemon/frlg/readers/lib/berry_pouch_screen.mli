(** Reader: the Berry Pouch (opened from the bag's Key Items). Not in the fork
    (Programs/MailGlitch/PokemonFRLG_MailGlitchActions waits 2 s after opening
    it instead). Reads the list window's blue border left and right of the berry
    list and the light blue band above the BERRY POUCH title (unverified on
    Switch). *)

val probes : Wire.probe_spec list

(** {1 Thresholds} *)

val max_distance : float
(** How far a box's channel shares may lie from its color's: 0.08. The two blues
    are 0.1 apart, the party's teal 0.17 from the band. *)

(** {1 Reader} *)

val berry_pouch : Effects.measurements -> bool
