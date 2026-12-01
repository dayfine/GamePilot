(** Reader: Violet's tile on the Switch's HOME menu, by HOME's title over the
    row ({!Switch.Home_title}): its last character, 紫, on console A's HOME in
    Traditional Chinese ("寶可夢 紫"; Scarlet's is 朱). *)

val title_template : string
(** ["src/games/pokemon/sv/assets/new-game/switch-home-title-violet-zh-Hant.png"],
    from the repo root: 紫, 45x44 at (426, 218) of console A's HOME with the
    cursor on Violet's tile (2026-11-30). It scores 0.000 there and 0.184 on
    Scarlet's tile (as ink, the daemon's score). *)

val title_id : string
(** The title probe's id (["sv.home_title"]), for reading its score. *)

val probes : title:Effects.template_hash -> Wire.probe_spec list
(** The title's probe, on the whole frame, with the uploaded template. *)

val on_violet_tile : Effects.measurements -> bool
(** The title scores {!Switch.Home_title.max_score} or less. *)

val tile_color : Switch.Home_screen.tile_color
(** Violet's tile colour for the HOME reader: purple, red 80 to 200, green 0 to
    100, blue 150 to 255. A guess from the tile art, not measured: the HOME
    reader's cursor and HOME detection do not need it. *)
