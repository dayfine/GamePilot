(** The hand on the party panel while a battle skill's ally is chosen. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The hand's blobs over the panel. *)

val read : Effects.measurements -> Party_member.place option
(** The member the hand is on; [None] when none is being chosen. *)
