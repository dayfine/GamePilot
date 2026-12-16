(** Reader: a far item beam, the thin pillar of light over a Poké Ball item 2 to
    4 seconds of running ahead, 24 to 120 pixels tall; {!Item_beam} reads the
    near ones (80 pixels and more, 1000 of its colour's pixels). GamePilot's
    own: the fork reads no beam. A far beam's middle is near white (saturation
    50 or less, value 240 or more) at a warm hue, its edges pink; the reader
    joins the pieces of one core-and-edge probe into thin straight pillars that
    stand on ground (the meadow's grass around them). The player's gloves and
    the companions' hands and skin share the hue but not the white core or the
    grass around. Known false reads, about 1 frame in 500 on Area Zero walks:
    the alert mark's [!], close pink Pokémon, a hand against the grass. *)

type beam = {
  foot_x : float;  (** the middle of its pieces' box *)
  foot_y : float;  (** its bottom, where the item lies *)
  height : float;
  width : float;  (** its pieces' joined box *)
}
(** One beam, in pixels of the 1920x1080 frame. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The core-and-edge probe over the whole frame, with each blob's share of
    grass around it. *)

val beams : Effects.measurements -> beam list
(** The far beams in view, tallest (nearest) first. None when the probe is
    missing. *)
