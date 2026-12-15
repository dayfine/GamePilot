(** Reader: the "!" a wild Pokémon shows above its head when it has noticed the
    player, in the overworld. It then runs at the player, so a walk that sees
    the mark heads away from it. GamePilot's own; the fork fights every battle
    and reads no mark.

    The mark is a HUD glyph: a pink-red bar over a dot with a white outline, for
    a moment inside a white burst. Its colour does not change with the light or
    with what is behind it. It shows for about 0.7 s, 30 to 110 pixels tall by
    how far the Pokémon is.

    Read from the 1080p feed. On frames saved 640 wide the white outline blurs
    and a far mark can be missed. A mark the frame's left or right side cuts is
    not read. *)

type mark = {
  x : float;
  y : float;
  w : float;
  h : float;
  solid : float;  (** the share of the bar's box that is the mark's colour *)
  ring : float;  (** the share of the ring around the bar that is white *)
}
(** One mark's bar, its bounding box in pixels of the 1920x1080 frame. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The mark-colour probe over the whole frame. *)

val marks : Effects.measurements -> mark list
(** The marks in view, tallest (nearest) first: the probe's blobs that are a
    solid upright bar ringed by white, wholly inside the frame. None when the
    probe is missing. *)

val centre : mark -> float * float
(** The middle of the mark's bar: the Pokémon stands below it. *)
