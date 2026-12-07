(** Shared HP-bar segment probes and filled-fraction reader for FRLG HUDs.
    GamePilot's own (not in the fork): classifies each horizontal segment by
    chroma, brightness and stddev so green, yellow and red fill separate cleanly
    from empty grey segments on both mGBA and Switch capture. *)

type layout = {
  prefix : string;
      (** Probe id prefix; segment [i] is [prefix ^ string_of_int i]. *)
  x : float;  (** Left edge in GBA picture pixels. *)
  y : float;  (** Top edge in GBA picture pixels. *)
  w : float;  (** Bar width in GBA picture pixels. *)
  h : float;  (** Bar height in GBA picture pixels. *)
  segments : int;  (** Number of equal-width horizontal segments to sample. *)
}
(** Position, size, segment count and probe-id prefix of one GBA HP bar. *)

val probes : layout -> Wire.probe_spec list
(** The [layout.segments] solid-colour probes spanning the bar. *)

val ratio : Effects.measurements -> layout -> float option
(** Filled fraction in [0.0 .. 1.0], or [None] when none of the bar's segment
    probes are present in the frame. *)

val rgb_chroma : Wire.rgb -> float * float
(** [(max_channel, max_channel -. min_channel)] for an RGB mean. *)
