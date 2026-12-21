(** Reader: Surf's mount under the player, the dark blue-purple shape a surfing
    player rides on, at the middle of the screen. GamePilot's own (the fork
    walks no water): it tells whether a step off the water happened. Seafoam
    Islands' icy floor reads like the mount, so a band across the player's legs
    must read dark too. *)

val probe_id : string
(** ["surf.blob"]: the probe's id. *)

val legs_probe_id : string
(** ["surf.legs"]: the legs band's probe id. *)

val probes : Wire.probe_spec list
(** Two [core.color_stats@1] boxes: the player's lower half and a band across
    their legs. *)

(** {1 Thresholds} *)

val max_sum : float
(** 340: the box's channel sum is at most this: dark. *)

val min_blue_over_red : float
(** -20: blue is at most 20 under red: the mount's blue-purple, not a dark
    floor. On shifted frames, surfing reads blue 9 over red at least, land 49
    under at least. *)

val min_blue_over_green : float
(** 0: blue is at least green: the mount's blue-purple, not dark tall grass. On
    shifted frames, surfing reads blue 11 over green at least; tall grass reads
    green well over blue. *)

val max_legs_sum : float
(** 290: the legs band's channel sum is at most this: the mount's darkest rows
    (264 at most), not Seafoam's floor (321 at least). *)

(** {1 Reader} *)

val surfing : Effects.measurements -> bool
(** The player rides Surf's mount: the box dark and blue, the legs band dark.
    False when a probe is missing. *)
