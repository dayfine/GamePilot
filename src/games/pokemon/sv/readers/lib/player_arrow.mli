(** Reader: the way the player faces, from the small yellow arrow beside the
    yellow dot at the minimap's centre. The fork has no such reader (PA/CC's SV
    programs never read the player's facing); this one is new.

    In the box 1702..1777 x 862..937 of the 1080p frame, the blobs whose pixels
    lie in red 225 to 255, green 170 to 235, blue 0 to 35: the arrow's
    orange-yellow (about (255, 207, 0)) and the dot's inner yellow, but not the
    view cone's paler yellow (its lines run green 240 and up, its fill blue 40
    and up) nor the orange of the map's icons (green under 160). The dot is a
    blob 14 to 32 px wide and high whose middle lies within 4 px of the
    minimap's centre (1739.2, 899.4); the arrow is the one blob of 25 to 160
    pixels, 5 to 17 px wide and high, whose middle lies 19 to 27 px from that
    centre (on 370 captures it lies 22.5 to 24.5 px out). The reading is the
    angle of the arrow's middle about the centre, clockwise from the minimap's
    up, radians from 0 up to 2 pi.

    The minimap turns with the camera, its view cone always up, so the reading
    is how far the player faces clockwise of the camera; with the radar's N
    ({!Radar_north.read}) it gives the player's compass heading
    ({!heading_deg}). On a north-locked minimap the reading is the compass
    heading itself, and {!heading_deg} with that minimap's N (0) still holds.

    No dot, no arrow (hidden under an icon), or two blobs on the arrow's ring (a
    yellow Pokémon icon beside the dot) read nothing. The middle of the arrow's
    box lies within 7 degrees of the arrow's centre of gravity (2 degrees on
    average). *)

val id : string
(** Probe id (["sv.player_arrow"]). *)

val box : Switch.Native_box.t
(** The 76x76 box about the minimap's centre that the probe searches. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The box's [core.find@1] probe, every frame. *)

val arrow_angle_of_blobs : Wire.Blob_find.blob list -> float option
(** The arrow's angle from the box's blobs, as {!read} computes it; for tests.
*)

val read : Effects.measurements -> float option
(** The arrow's angle, radians clockwise from the minimap's up, from 0 up to 2
    pi; [None] when the dot or a single arrow does not read, or the probe is
    missing. *)

val heading_deg : north:float -> arrow:float -> float
(** [heading_deg ~north ~arrow]: the player's compass heading, degrees clockwise
    from north (0 up to 360), from the radar's N angle ({!Radar_north.read}) and
    the arrow's ({!read}), both radians. *)

type facing_gap = {
  off_camera_deg : float;
      (** How far the player faces clockwise of the camera, degrees, above -180
          and at most 180: the arrow's angle, signed. *)
  off_target_deg : float;
      (** How far the player faces clockwise of the target bearing, degrees,
          above -180 and at most 180. *)
}
(** How the player's facing stands to the camera and to a target bearing. *)

val facing_gap : north:float -> arrow:float -> target_deg:float -> facing_gap
(** [facing_gap ~north ~arrow ~target_deg]: the gaps for a walk that means to
    head [target_deg] (compass degrees clockwise from north); a walk that pushes
    the stick straight up should see both near 0. *)
