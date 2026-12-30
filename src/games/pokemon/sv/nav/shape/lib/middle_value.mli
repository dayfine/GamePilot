(** Values by their order. GamePilot's own. *)

val at_share : float -> float list -> float option
(** The value this share of the way (0 to 1) from the least to the largest,
    between two neighbours in proportion; [None] of none. *)

val median : float list -> float option
(** {!at_share} one half. *)
