(** Reader: the way the player faces, from the small yellow arrow beside the dot
    at the minimap's centre: its angle clockwise of the minimap's up (the
    camera, as the minimap turns with it), and with {!Radar_north.read} the
    player's compass heading. No dot, no arrow (under an icon) or two arrow-like
    blobs read nothing. The fork has no such reader (PA/CC's SV programs never
    read the player's facing); this one is new. *)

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
