(** Reader: Glaseado's Gym icon on the minimap, by its Ice-type badge (a cyan
    disc with a white snowflake at the leader portrait's lower right), and the
    bearing and distance from the player (the minimap's centre) to the icon. The
    minimap turns with the camera, so the bearing is the left stick's angle that
    walks at the Gym. The fork has no such reader; this one is GamePilot's own.

    The badge alone is read: the portrait differs by leader and the type badge
    by type, so another Gym needs its type's colour and template. Under the
    radar's yellow beam or the player's dot the badge changes colour or breaks
    up and reads nothing. *)

type icon = {
  x : float;  (** the portrait's centre, pixels of the 1920x1080 frame *)
  y : float;
  bearing_deg : float;
      (** degrees clockwise from the minimap's up (the camera's forward), 0 up
          to 360 *)
  distance_px : float;  (** from the minimap's centre, 1080p pixels *)
  score : float;  (** the badge's template score, lower is closer *)
}
(** One icon. *)

val template : string
(** ["src/games/pokemon/sv/assets/templates/gym_badge_ice.png"] from the repo
    root: the badge's blob in this filter's range, cropped from a 1080p capture
    (the test image [failure-ne] at (1765, 921), 33x34). *)

val id : string
(** Probe id (["sv.minimap_gym_icon"]). *)

val box : Switch.Native_box.t
(** The 250x250 square about the minimap's centre, (0.8411, 0.7167, 0.1302,
    0.2315) of the frame. *)

val centre : float * float
(** The minimap's centre, (1740, 899) of the 1920x1080 frame. *)

val probes : picture:Wire.box -> template:string -> Wire.probe_spec list
(** The box's [core.find@1] probe, the template's hash (or, offline, its file
    name) asking for each blob's score. *)

val max_score : float
(** 80: a blob scoring this or more is not the badge. *)

val is_badge : Wire.Blob_find.blob -> bool
(** Whether the blob is the badge: its aspect, fill and score. *)

val read : Effects.measurements -> icon option
(** The best-scoring badge's icon; [None] when no blob is the badge or the probe
    is missing. *)
