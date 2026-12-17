(** Reader: the item beam, the thin pink-red pillar of light standing over a
    Poké Ball item on the ground. It marks a waypoint of Area Zero's route (the
    item just right of a grey rock). GamePilot's own: the fork reads no beam.
    Near beams only (80 pixels tall or more). Known false reads: a companion's
    red legs in full sun, the alert mark's burst in a 640-wide frame scaled up,
    and some red-lit indoor scenes. *)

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
