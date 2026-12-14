(** A walk's ["stay_centred"] check ({!Sv_rules.Walk_args.stay_centred}): the
    corridor reads ({!Sv_readers.Minimap_corridor}) a leg's hold sees, frame by
    frame, and whether two in a row put the player further than [max_ratio] half
    widths from the centre line. A frame with no overworld or no reading neither
    counts nor breaks the row. GamePilot's own. *)

type t
(** The reads seen so far on one walk. *)

val make : max_ratio:float -> t
(** No read seen yet. *)

val observe :
  t -> overworld:bool -> Sv_readers.Minimap_corridor.t option -> unit
(** One frame's read. *)

val off_centre : t -> Sv_readers.Minimap_corridor.t option
(** The second read in a row past [max_ratio], once there has been one. *)

val message : t -> Sv_readers.Minimap_corridor.t -> string
(** The failure's text: the read's offset, half width and ratio, 1080p px. *)
