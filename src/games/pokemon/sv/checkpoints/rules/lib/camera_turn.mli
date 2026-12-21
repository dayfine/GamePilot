(** How far SV's camera turns for a right-stick press held full left or right,
    from right-stick full circles (8 x 530 ms and 14 x 300 ms standing taps, the
    view closed on its start frame): 0.088 deg/ms, with no focal length
    involved. A press under 100 ms turns about 15 ms less than it is held.
    GamePilot's own. *)

val deg_per_ms : float
(** 0.088: degrees for each ms of a press past its short-tap loss. *)

type short_tap = { under_ms : float; lost_ms : float }
(** A press held under [under_ms] turns [lost_ms] less than it is held. *)

val short_tap : short_tap
(** Under 100 ms, 15 ms lost. *)

val turned_ms : float -> float
(** The ms of a press of [hold_ms] that turn the camera. *)

val hold_ms : rate_deg_per_ms:float -> float -> float
(** The press that turns [deg] (either way) at [rate_deg_per_ms], its short-tap
    loss made up; a turn that falls between a short tap's most and [under_ms] is
    held [under_ms]. *)
