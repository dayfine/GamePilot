(** Draws a line of text the way the game does (each glyph's width moves the
    pen; Latin text has no letter spacing), on a background of fixed width so
    that a shorter word does not match the start of a longer one. The drawing is
    a mask, text in {!ink} and the rest in {!paper}, so a template match finds
    the text whatever its colour. *)

type rgb = { r : int; g : int; b : int }
(** 0..255 per channel *)

val ink : rgb
(** Black. *)

val paper : rgb
(** White. *)

type image = { width : int; height : int; pixels : Bytes.t }
(** 8-bit RGB, row by row, 3 bytes per pixel. *)

val png : image -> (string, string) result
(** The image as a PNG file's bytes ({!Png_encoding.encode_rgb}). *)

val text_width : Glyph_table.t -> string -> (int, string) result
(** The UTF-8 text's width in game pixels, or [Error] naming a character the
    font lacks. *)

val draw_mask :
  ?layer:Glyph_table.pixel ->
  Glyph_table.t ->
  width:int ->
  indent:int ->
  top:int ->
  height:int ->
  string ->
  (image, string) result
(** [draw_mask glyphs ~width ~indent ~top ~height text] draws [text] from
    [indent] onto a [width]-pixel background, keeping glyph rows [top] ..
    [top + height - 1]; [Error] for a missing character or text that does not
    fit. [layer] [Shadow] draws the outline in {!ink} instead of the text. *)
