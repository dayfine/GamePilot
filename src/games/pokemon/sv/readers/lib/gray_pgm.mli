(** A binary PGM ([P5], maxval 255): the 8-bit gray maps the minimap is matched
    against. *)

type t = { width : int; height : int; pixels : string }
(** [width] x [height] pixels, row by row. *)

val decode : string -> (t, string) result
(** [decode bytes]: the header (comments allowed) and exactly [width * height]
    pixel bytes, or why not. *)
