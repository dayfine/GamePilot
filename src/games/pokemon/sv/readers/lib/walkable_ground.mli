(** Walkable Area Zero floor coverage combining lower-half HSV sectors (avoiding
    the bottom-right minimap symmetrically) with a connected-to-feet texture BFS
    on [core.gray_pixels@1] ([y = 16%..88%]) intersected with three lookahead
    grass+trail HSV boxes ([y = 26%..59%]) so smooth blue-gray rock walls and
    water cannot masquerade as walkable floor. Only grass, tan trail and bright
    stone count: a cave floor reads near 0, not walkable, and so does grass in
    very dark shade. Used by [Sv_avoid.Ground_centering] to stay centered away
    from rock walls and cliff edges. GamePilot's own. *)

type reading = {
  left : float;  (** Left sector walkable share, in [0..1]. *)
  centre : float;  (** Centre sector walkable share, in [0..1]. *)
  right : float;  (** Right sector walkable share, in [0..1]. *)
  left_hazard : bool;
      (** Left sector below hazard floor while right is open. *)
  right_hazard : bool;
      (** Right sector below hazard floor while left is open. *)
  player_anchor : float;
      (** Player backpack share in the lower-centre torso anchor, in [0..1];
          drops to [0.] when the player falls off a cliff. *)
}
(** Per-frame walkable-ground shares and side wall/cliff flags. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Ten probes: five symmetric lower-half [core.find@1] HSV probes avoiding the
    minimap, three lookahead ([y = 26%..59%]) grass+trail HSV probes, one player
    backpack torso-anchor probe, and one scaled [core.gray_pixels@1] band
    ([y = 16%..88%]) for connected-to-feet corridor flood fill. *)

val read : Effects.measurements -> reading
(** Sector walkable shares and hazard flags on one frame; when the grayscale
    band is present, returns the lookahead connected-to-feet BFS shares
    intersected with the lookahead grass+trail HSV shares (falling back to the
    lower-half HSV shares when absent). Missing probes read [0.]. *)
