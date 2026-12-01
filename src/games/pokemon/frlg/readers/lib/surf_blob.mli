(** Reader: Surf's mount under the player, the dark blue-purple shape a surfing
    player rides on, at the middle of the screen where FireRed keeps the player.
    GamePilot's own (the fork walks no water): after a walk steps off the water,
    it tells whether the step off happened. Measured on console B
    (2026-11-30-26-seafoam-west-entrance-testing-5) and on mGBA (testing-6):
    surfing, the box reads a channel sum of 243 to 304, blue over red; the
    player on sand, a path or a Center's floor 361 to 504, blue under red. *)

val probe_id : string
(** ["surf.blob"]: the probe's id. *)

val probes : Wire.probe_spec list
(** One [core.color_stats@1] box over the player's lower half. *)

(** {1 Thresholds} *)

val max_sum : float
(** 340: the box's channel sum is at most this: dark. *)

val min_blue_over_red : float
(** -20: blue is at most 20 under red: the mount's blue-purple, not a dark
    floor. Surfing, blue reads 9 to 51 over red; on land 49 to 79 under it
    (frames shifted x0.9, x1.1, +-12 a channel and greyed: the test's headroom).
*)

(** {1 Reader} *)

val surfing : Effects.measurements -> bool
(** The player rides Surf's mount: the box dark and blue. False when the probe
    is missing. *)
