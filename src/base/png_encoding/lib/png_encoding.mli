(** Encodes 8-bit images as PNG files, stdlib only: the zlib stream uses stored
    (uncompressed) deflate blocks, which every decoder reads. Templates are a
    few kilobytes, so compression would not pay for its code. Moved from
    [frlg_text], which drew its text templates with it, so that any game can
    upload a template it builds at run time (BDSP's eye templates). *)

val encode_rgb : width:int -> height:int -> string -> (string, string) result
(** The PNG file's bytes for [width * height] RGB pixels, 3 bytes each, row by
    row; [Error] when the bytes do not fill the image or it is empty. *)

val encode_gray : width:int -> height:int -> string -> (string, string) result
(** The PNG file's bytes for [width * height] 8-bit grayscale pixels, row by
    row; [Error] as {!encode_rgb}. *)
