(** Reader: which Poké Ball the battle's X-button ball carousel shows.

    Ported in purpose, not in method, from the fork's
    PokemonBDSP/Inference/Battles/PokemonBDSP_BattleBallReader.cpp, which
    matches the icon box against the SwSh Poké Ball sprite sheet
    (PokemonBDSP_PokeballSpriteMatcher.cpp: cropped to the sprite, scaled),
    reads the name by OCR in the game's language to settle ties, and the count
    by OCR. Here instead: our own 32x32 templates cut from BDSP captures (the
    SwSh sprites score about 0.12 on every BDSP icon, theirs and the others
    alike, with this probe, so none of them, Master and Timer included, can
    stand in for a capture), no OCR of the name (the icons alone tell the ten
    balls apart), no read of the count, and two colour strips to tell the
    carousel is up. Measured on console A's 1920x1080 captures of 2026-11-30 (a
    Latios battle, the game in Traditional Chinese): the carousel shows one ball
    at a time in a white name box with a blue-grey count box at its right, the
    ball's icon at (1192, 711), 46x46.

    - The carousel is up when the name box's white strip left of the icon (1180,
      706, 8, 56) and the count box's strip left of its number (1680, 706, 20,
      56) are each 0.90 or more their colour (1.00 on every capture).
    - The ball is found by a [core.template_match@1] probe of its icon's middle,
      32x32 (assets/ball-icon-*.png, cut from the same captures at (1199, 718)),
      in the window (1185, 704, 60, 60). The shown ball's own template scores
      0.0071 at most (shifted as another capture card might show it), every
      other ball's 0.0360 at least; the limit is 0.015, and the best under it is
      the ball. A ball with no template (Master, Timer, ...) reads as
      {!Unknown_ball}, as every capture does read with its own template left
      out. Icons do not depend on the game language; the ball's name next to the
      icon is not read.

    TODO(test): each template is cut from the one capture its own score is
    measured on (0.0000 unshifted); a second capture of each ball would show how
    far another frame moves it. *)

val icon_assets : (string * string) list
(** Each ball with an icon template and the template's repo path: Poké, Premier,
    Great, Dusk, Quick, Dive, Nest, Net, Ultra and Luxury Ball (the balls of
    console A's Bag, 2026-11-30). No Master or Timer Ball template yet: neither
    was in that Bag. *)

val icon_asset : string -> string option
(** The repo path of the named ball's icon template ("Ultra Ball"); [None] for a
    ball with no template. *)

val probes :
  picture:Wire.box ->
  icons:(string * Effects.template_hash) list ->
  Wire.probe_spec list
(** The carousel's two strips and, for each named ball, its icon's probe (the
    icon uploaded as {!icon_asset}'s file), relative to [picture]. *)

(** The ball the carousel shows. *)
type view =
  | Ball of string  (** A ball named in the probes' [icons]. *)
  | Unknown_ball  (** A ball none of their templates matches. *)

val read : Effects.measurements -> string list -> view option
(** The carousel's ball among the named ones (those subscribed); [None] when the
    carousel is not up. *)

val describe : Effects.measurements -> string list -> string
(** The strips' shares and the named balls' icon scores, for a log line. *)
