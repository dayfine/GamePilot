(** Reader: a Titan standing in view on open ground, and where: the box of its
    colours on the screen and how far its middle is from the screen's.

    GamePilot's own: the fork has no reader for it (it rides at the Titan's
    fixed map marker). A [core.find@1] probe over the top 45% of the screen with
    eighteen colour ranges (the .ml): the crimson of its spikes and toes and
    the violet of its back plates, colours that sand, rock, sky and the wild
    Pokémon around it do not have. The largest blob and every blob near it are
    the Titan when they hold enough pixels.

    So far it knows Great Tusk's colours only. It does not see a Titan inside
    the dust it raises as it rolls (its colours wash out to sand's), or one
    narrower than about 5% of the screen. It is for sand under a day or dusk
    sky: a town's signs, violet flowers in grass and the ride itself (when the
    camera pulls far back) carry the same colours, and so do a battle's and a
    menu's pictures, so read it in the overworld only. *)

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
