(** The stack of hay bales beyond the mat at the north end of each pen of
    Turffield's Gym mission, which falls when the pen's last Wooloo lands: two
    [core.find@1] probes for its orange (red at least 150, green 80 to 135, blue
    at most 65). One looks between the top strip and the dirt near the player,
    with a large minimum area that keeps out the count board's digits; the other
    looks in the top strip, where this pen's bales show from its south half.
    When the last Wooloo lands, a cutscene shows the board and then the bales
    falling, close up and without the player. New code, no fork counterpart. *)

val probe_id : string
(** The [core.find@1] probe's id below the top strip. *)

val far_probe_id : string
(** The [core.find@1] probe's id in the top strip. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Both probes. *)

val read : Effects.measurements -> Wire.Blob_find.blob list
(** The bales' orange blobs below the top strip; none when no bales are in view
    there. *)

val in_view : Effects.measurements -> bool
(** Whether the bales are in view below the top strip. *)

val far_in_view : Effects.measurements -> bool
(** Whether bales are in view in the top strip: this pen's, seen from far. *)

val falling : Effects.measurements -> bool
(** Whether the frame is the cutscene of the bales falling: a blob of at least
    75000 pixels and no player in view ({!Wooloo_flock.player}). *)
