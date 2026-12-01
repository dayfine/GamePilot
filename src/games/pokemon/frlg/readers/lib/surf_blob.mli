(** Reader: Surf's mount under the player, the dark blue-purple shape a surfing
    player rides on, at the middle of the screen where FireRed keeps the player.
    GamePilot's own (the fork walks no water): after a walk steps off the water,
    it tells whether the step off happened. Measured on console B
    (2026-11-30-26-seafoam-west-entrance-testing-5): surfing, the box's mean is
    about (85, 78, 107), a channel sum near 270 with blue 25 to 45 over red; the
    player on sand, grass or a path reads a sum of 348 to 490 with blue under
    red. *)

val probes : Wire.probe_spec list

(** {1 Thresholds} *)

val max_sum : float
(** 340: the box's channel sum is at most this: dark. *)

val min_blue_over_red : float
(** 15: blue is at least this over red: the mount's hue, not a dark floor. *)

(** {1 Reader} *)

val surfing : Effects.measurements -> bool
(** The player rides Surf's mount: the box dark and blue. False when the probe
    is missing. *)
