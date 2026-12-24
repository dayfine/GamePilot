(** Reader: the "!" a wild Pokémon shows above its head when it has noticed the
    player; it then runs at the player, so a walk that sees the mark heads away
    from it. GamePilot's own: the fork reads no mark.

    The mark is a HUD glyph, a pink-red bar over a dot with a white outline; a
    little darker in the shade. It shows for about 0.7 s. Read from the 1080p
    feed: on frames saved 640 wide a far mark can be missed, and a mark the
    frame's side cuts is not read. *)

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

val likeness : Effects.measurements -> float
(** How near the frame comes to showing a mark: its likeliest upright shape's
    solidness and white ring as shares of the reader's limits, the lesser of the
    two. [marks] is not empty exactly when this is 1 or more; 0 with no such
    shape. The tests print their headroom with it. *)

val centre : mark -> float * float
(** The middle of the mark's bar: the Pokémon stands below it. *)
