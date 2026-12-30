(** The player's own hair and pack, which {!Standout_place} leaves out where the
    player runs straight on: in a turn they are beside that place, and are told
    by their colours. *)

val as_low_as_a_head : Standout_shapes.box -> bool
(** Whether its middle is no higher in the picture than the heads of the player
    and of whoever is near. *)

val is_hair : brights:Wire.Blob_find.blob list -> Standout_shapes.box -> bool
(** Whether a warm shape is the player's hair: as high and as wide as the head,
    and next to none of the [brights], the picture's yellow and orange pieces,
    on it. A Girafarig has some, but far off in the shade, where it is narrower.
*)

val is_pack : reds:Wire.Blob_find.blob list -> Standout_shapes.box -> bool
(** Whether a light violet body is the shine on the player's pack: the [reds],
    the picture's red and pink pieces, are a good part of it, and it is no
    higher than people's heads. *)
