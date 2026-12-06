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

val north_of :
  player_y:float -> Wire.Blob_find.blob list -> Wire.Blob_find.blob list
(** The mats wholly north of the player's row: the pen's own, where its Wooloo
    land. A mat the player stands on is the last pen's. Here and below, the blue
    inside a mat's pictures, a blob inside another, goes with its mat. *)

val south_of :
  player_y:float -> Wire.Blob_find.blob list -> Wire.Blob_find.blob list
(** The mats wholly south of the player's row: the last pen's, at this pen's
    south edge. *)

val beside_or_ahead : player_y:float -> Wire.Blob_find.blob list -> bool
(** Whether a mat's top edge is north of the player's row and far enough down
    the frame that the bales beyond it, if standing, are clear of the top strip.
*)
