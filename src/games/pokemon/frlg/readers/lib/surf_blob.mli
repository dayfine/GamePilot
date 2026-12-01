(** Reader: Surf's mount under the player, the dark blue-purple shape a surfing
    player rides on, at the middle of the screen where FireRed keeps the player.
    GamePilot's own (the fork walks no water): after a walk steps off the water,
    it tells whether the step off happened. Measured on console B
    (2026-11-30-26-seafoam-west-entrance-testing-5) and on mGBA (testing-6):
    surfing, the box reads a channel sum of 243 to 304, blue over red; the
    player on sand, a path or a Center's floor 361 to 504, blue under red.
    Seafoam Islands' icy floor reads like the mount in that box (B3F's shore
    (21, 10) on mGBA, 2026-11-30: 307, blue 1 over red), so a second, narrower
    band across the player's legs must read dark too: surfing at most 264 there,
    standing on Seafoam's floor at least 321. *)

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
    floor. Surfing, blue reads 9 to 51 over red; on land 49 to 79 under it
    (frames shifted x0.9, x1.1, +-12 a channel and greyed: the test's headroom).
*)

val max_legs_sum : float
(** 290: the legs band's channel sum is at most this: the mount's darkest rows,
    not the player's legs over a floor. *)

(** {1 Reader} *)

val surfing : Effects.measurements -> bool
(** The player rides Surf's mount: the box dark and blue, the legs band dark.
    False when a probe is missing. *)
