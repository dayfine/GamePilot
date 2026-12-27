(** What the reader of the grass's end gets from one picture, made up. *)

val picture : Wire.box
(** The whole of it, as the reader is given it. *)

val shows : at_ms:float -> edge_row:float option -> Effects.measurements
(** The grass ends at this row of 1080; [None] shows no grass at the feet. *)
