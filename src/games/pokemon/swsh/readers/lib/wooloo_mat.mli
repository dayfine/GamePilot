(** The blue mat at the north end of each pen of Turffield's Gym mission, where
    herded Wooloo land, from one [core.find@1] probe for its blue (red at most
    130, green 60 to 160, blue at least 140: nothing else in a pen is that
    blue). A pen's Wooloo are those south of the mat: a flock that has landed
    merges with the mat's white pictures into one blob whose centre is on the
    mat, and the count board beside it reads as wool too, level with the mat.
    New code, no fork counterpart. *)

val probe_id : string
(** The [core.find@1] probe's id. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The probe over the frame below the top strip. *)

val read : Effects.measurements -> Wire.Blob_find.blob list
(** The mat's blue blobs; none when the mat is not in view. *)

val beyond : Wire.Blob_find.blob list -> Wooloo_flock.blob -> bool
(** Whether a blob's centre is level with or north of a mat's bottom edge: on
    the mat, or beside it (the count board). *)
