(** The menu's numbers ("634/2191", "298991") in a box of grey pixels: the light
    glyphs are cut apart and each compared with the ten digits' shapes. *)

type picture = { width : int; height : int; pixels : string }
(** 8-bit grey pixels, row by row ([core.gray_pixels@1]). *)

val read : picture -> string option
(** The digits and slashes from left to right; [None] when nothing light shows
    or a glyph is like no digit. *)

val number : picture -> int option
(** A box holding one number. *)

val out_of : picture -> (int * int) option
(** A box holding ["now/most"]; [None] also when [now] is above [most]. *)
