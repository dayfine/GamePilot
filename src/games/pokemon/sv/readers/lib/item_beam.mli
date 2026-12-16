(** Reader: the item beam, the thin pink-red pillar of light over a Poké Ball
    item on the ground; it marks a waypoint of Area Zero's route. GamePilot's
    own: the fork reads no beam. One colour probe over the whole 1080p frame;
    the reader joins the pieces the daemon's blobs cut a beam into. It reads
    near beams, 80 pixels tall or more, not far ones. Known false reads: a
    companion's red legs in full sun, the alert mark's burst in a 640-wide frame
    scaled up, some red-lit indoor scenes. *)

type beam = {
  foot_x : float;  (** the middle of its lowest piece *)
  foot_y : float;  (** its bottom, where the item lies *)
  height : float;
  width : float;  (** its pieces' joined box, slant included *)
}
(** One beam, in pixels of the 1920x1080 frame. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The beam-colour probe over the whole frame. *)

val beams : Effects.measurements -> beam list
(** The beams in view, tallest (nearest) first. None when the probe is missing.
*)
