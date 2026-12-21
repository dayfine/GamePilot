(** Reader: Scarlet's or Violet's tile under the cursor on the Switch's HOME
    menu, by the tile's art: Koraidon or Miraidon above the logo. The logo and
    HOME's title over the row are in the console's language (寶可夢 朱 in
    Traditional Chinese, Pokémon Scarlet in English); the art above the logo is
    the same in every language. A grayscale normalized cross-correlation
    ([core.template_ncc@1]) searches each of the four whole tiles in view; the
    cursor's tile is read by {!Switch.Home_screen.cursor}, whose probes
    ({!Switch.Home_screen.probes}) must be subscribed too. *)

(** The two games. *)
type game =
  | Scarlet  (** Pokémon Scarlet: Koraidon. *)
  | Violet  (** Pokémon Violet: Miraidon. *)

val art_template : game -> string
(** From the repo root, 330x140 grayscale, cut from y 320 of a 1920x1080 HOME
    frame, 2 pixels in from the tile's left edge: Scarlet's from an English HOME
    (["src/games/pokemon/sv/assets/new-game/switch-home-art-scarlet.png"]),
    Violet's from a Traditional Chinese one (["...-violet.png"]). *)

val art_id : game -> int -> string
(** The art probe's id on tile [k] in view (["sv.home_art_scarlet0"] to
    ["sv.home_art_violet3"]), for reading its score. *)

val probes : game -> art:Effects.template_hash -> Wire.probe_spec list
(** The game's art probes, one on each whole tile in view, with its uploaded
    template. *)

val min_score : float
(** 0.8: under the cursor, the art scores 0.91 at least on its own tile and 0.25
    at most on another game's (test_home_tile: both languages, 1080p and
    640x360, colours shifted); on any tile in view, another game's 0.53 at most
    (Violet's on Brilliant Diamond's Dialga). *)

val on_tile : game -> Effects.measurements -> bool
(** The cursor is on a tile in view and the game's art scores {!min_score} or
    more there. *)

val tile_color : game -> Switch.Home_screen.tile_color
(** The tile's colour for the HOME reader: Scarlet red (red 150 to 255, green 0
    to 100, blue 0 to 120), Violet purple (red 80 to 200, green 0 to 100, blue
    150 to 255). Guesses from the tile art, not measured: the HOME reader's
    cursor and HOME detection do not need them. *)
