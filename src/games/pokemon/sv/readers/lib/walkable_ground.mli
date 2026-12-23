(** Walkable Area Zero floor coverage across all three terrain palettes (sunlit
    and shaded grass, tan dirt/rock trail, and cave stone) in symmetric lower-
    half sectors that avoid the bottom-right minimap. Used by
    [Sv_walk.Ground_centering] to stay centered away from rock walls and cliff
    edges. GamePilot's own. *)

type reading = {
  left : float;  (** Left lower-sector walkable share, in [0..1]. *)
  centre : float;  (** Centre lower-sector walkable share, in [0..1]. *)
  right : float;  (** Right lower-sector walkable share, in [0..1]. *)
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
(** Five symmetric [core.find@1] HSV probes covering upper and lower bands of
    the left and right sectors (excluding the minimap symmetrically) plus the
    centre sector. *)

val read : Effects.measurements -> reading
(** Sector walkable shares and hazard flags on one frame; missing probes read
    [0.]. *)
