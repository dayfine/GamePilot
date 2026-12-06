(** The stack of hay bales beyond the mat at the north end of each pen of
    Turffield's Gym mission, which falls when the pen's last Wooloo lands: one
    [core.find@1] probe for its orange (red at least 150, green 80 to 135, blue
    at most 65) between the top strip and the dirt near the player, with a large
    minimum area that keeps out the count board's digits. Bales in the top strip
    (the next pen's, or this pen's seen from its south end) do not count. New
    code, no fork counterpart. *)

val probe_id : string
(** The [core.find@1] probe's id. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The probe over the frame between the top strip and the near dirt. *)

val read : Effects.measurements -> Wire.Blob_find.blob list
(** The bales' orange blobs; none when no bales are in view. *)

val in_view : Effects.measurements -> bool
(** Whether the bales are in view. *)
