(** Reader: the green "?" a wild Pokémon shows above its head when it is curious
    about the player; about a second later it comes at the player (a Venomoth
    flies in), so a walk that sees the mark keeps away from it. GamePilot's own:
    the fork reads no mark.

    The mark is a HUD glyph, a green question mark with a white outline; its
    colour does not change with the light. A mark the frame's side cuts is not
    read. Found on frames 960 wide and on 1080p ones. *)

type mark = {
  x : float;
  y : float;
  w : float;
  h : float;
  solid : float;  (** the share of the hook's box that is the mark's green *)
  ring : float;  (** the share of the ring around the hook that is white *)
}
(** One mark's hook (the "?" without its dot), its bounding box in pixels of the
    1920x1080 frame. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The mark-colour probe over the whole frame. *)

val marks : Effects.measurements -> mark list
(** The marks in view, tallest (nearest) first: the probe's blobs that are a
    hook of the mark's shape ringed by white, wholly inside the frame. None when
    the probe is missing. *)

val centre : mark -> float * float
(** The middle of the mark's hook: the Pokémon is below it. *)
