(** Base64 (RFC 4648, standard alphabet, padded): how bytes travel in
    [probe.upload_template], [probe.upload_point_map], [core.gray_pixels@1] and
    [core.pixel_shifts@1]. *)

val encode : string -> string
(** The padded standard base64 of these bytes. *)

val decode : string -> string option
(** [None] unless the text is padded standard base64. *)
