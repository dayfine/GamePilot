(** Reader: a Titan in view on open ground in the overworld, and where: the box
    of its colours and how far its middle is from the screen's.

    GamePilot's own: the fork has no reader for it (it rides at the Titan's
    fixed map marker). A [core.find@1] probe over the top of the screen; so far
    it knows Great Tusk's colours only. What it cannot see and what it mistakes
    for a Titan are in the .ml. *)

type sighting = {
  x_offset : float;
      (** the box's middle minus the screen's, in screen widths: negative to the
          left, [-0.5..0.5] *)
  box : Switch.Native_box.fractions;
      (** the box round the Titan's coloured blobs, in fractions of the screen;
          cut at the search box's edges, and smaller than the Titan (its grey
          belly and tusks are not in it) *)
  strength : float;
      (** the blobs' pixels at 1080p, summed over the ranges (which overlap):
          grows as the Titan nears *)
}
(** Where the Titan shows. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The [core.find@1] probe over the search box: the whole width, the top 45% of
    the screen (above the ride's crest, clear of the minimap). *)

val candidate : Effects.measurements -> sighting option
(** The largest blob with every blob near it, however few their pixels: what
    {!read} judges, for a log line or a headroom report. [None] with no blob off
    the ride, or with the probe missing. *)

val min_strength : float
(** The fewest pixels {!read} takes for the Titan. *)

val read : Effects.measurements -> sighting option
(** The {!candidate} when it holds {!min_strength} pixels and is not a flat
    line: the Titan's sighting. *)

val shown : Effects.measurements -> bool
(** {!read} found the Titan. *)
