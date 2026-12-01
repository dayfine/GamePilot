(** Reader: Scarlet's or Violet's tile on the Switch's HOME menu, by HOME's
    title over the row ({!Switch.Home_title}): its last character on console A's
    HOME in Traditional Chinese, 朱 for Scarlet ("寶可夢 朱"), 紫 for Violet ("寶可夢
    紫"). The titles are Chinese text: a console whose HOME shows another
    language finds neither tile. *)

(** The two games. *)
type game =
  | Scarlet  (** Pokémon Scarlet, 朱. *)
  | Violet  (** Pokémon Violet, 紫. *)

val title_template : game -> string
(** From the repo root, cut from console A's HOME with the cursor on the game's
    tile (2026-11-30), 45x44: Scarlet's 朱 at (832, 218)
    (["src/games/pokemon/sv/assets/new-game/switch-home-title-scarlet-zh-Hant.png"]),
    Violet's 紫 at (426, 218) (["...-violet-zh-Hant.png"]). *)

val title_id : game -> string
(** The title probe's id (["sv.home_title_scarlet"], ["sv.home_title_violet"]),
    for reading its score. *)

val probes : game -> title:Effects.template_hash -> Wire.probe_spec list
(** The game's title probe, on the whole frame, with its uploaded template. *)

val on_tile : game -> Effects.measurements -> bool
(** The game's title scores {!Switch.Home_title.max_score} or less. *)

val tile_color : game -> Switch.Home_screen.tile_color
(** The tile's colour for the HOME reader: Scarlet red (red 150 to 255, green 0
    to 100, blue 0 to 120), Violet purple (red 80 to 200, green 0 to 100, blue
    150 to 255). Guesses from the tile art, not measured: the HOME reader's
    cursor and HOME detection do not need them. *)
