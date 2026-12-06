(** Reader: Pokémon HOME's screens before and after the boxes, on the whole
    1080p frame (Traditional Chinese UI on console B), measured on console B's
    captures of 2026-11-24 (the BDSP banking run, [test/images]).

    - The main menu (主選單): its orange 寶可夢 button fills over 0.45 of (1075, 238,
      653, 130) (red over 210, green 121 to 204, blue under 60): 0.67 on the
      menu, 0.03 at most elsewhere.
    - The bottom banner (logging in, saving, saved): a white strip along its top
      (307, 864, 1306, 22), and whether each of its two text lines (288, 896,
      864, 49) and (288, 967, 864, 54) holds text (stddevs summing to 60 or
      more; a blank line reads 0, a line of text 136 at least). "Saving"
      (正在儲存紀錄……/請勿關閉) is two lines and "saved" (已確實儲存紀錄了！) is taken to be one.
      No capture of the saved banner survives: that is a guess.
    - The game list (請選擇要連動的遊戲軟體): a 3x3 grid of 194 px tiles from (1046, 344),
      267 across and 222 down. The page is light above the game's card ((100,
      200, 800, 40): means summing to 400 or more, stddevs to 30 or less); the
      cursor's tile has the orange frame along its top (1.00 of the strip; 0.00
      on the others), and a game's tile shows its icon (a
      [core.template_match@1] probe per tile, the icon's middle 134 px).
    - The message box (a message waiting for A, such as the warning that Pokémon
      marked "?" reach fewer games once saved): the bottom banner with a teal ▼
      bobbing at its right end, measured on console A's capture of 2026-12-05
      (HOME 284 dropped into the game's box 24). A [core.line_shares@1] probe
      over (1750, 950, 90, 100) counts teal (green over 150, over red by 60,
      blue over red by 40; the arrow is (95, 219, 199)) row by row. The arrow's
      marked rows (0.05 or more) run 26 px (1005 to 1030, 999 to 1032 as it
      bobs), widest near the top (0.50; its first row 0.93 of that) down to 0.13
      of it at the tip. Live on console A's run 2026-12-05-01-dex-sync-testing-7
      it read 25 or 26 rows, its first 0.93 to 0.96 of the widest and its last
      0.11 to 0.16. An arrow: a run of 24 to 30 rows, its first row 0.8 of the
      widest or more and its last 0.3 or less. The loading ball that logging in
      and saving show in the same place spins through 160 shapes on that run (19
      to 62 rows), its first row 0.54 of the widest at most; a looser test
      (first row 0.5, 32 rows at most) took three of them for the arrow while
      saving. *)

val probes : game_icon:Effects.template_hash -> Wire.probe_spec list
(** Every probe, with the game's icon template for the game list. *)

val main_menu : Effects.measurements -> bool
(** Pokémon HOME's main menu shows. *)

(** The bottom banner. *)
type banner =
  | No_banner  (** no bar at the bottom *)
  | Blank  (** the white bar, no text (between login lines) *)
  | One_line  (** text on the first line only: taken to be "saved" *)
  | Two_lines  (** "logging in" or "saving" *)

val banner : Effects.measurements -> banner
(** The bottom banner as read. *)

val message_box : Effects.measurements -> bool
(** The bottom banner shows with the message box's ▼: HOME waits for A. *)

val banner_to_string : banner -> string
(** Its name, for a log line. *)

type tile = { row : int; col : int }
(** A tile of the game list, 0-based from the top left. *)

val cursor_tile : Effects.measurements -> tile option
(** The tile with the orange frame: the game list shows. *)

val game_tile : Effects.measurements -> tile option
(** The first tile whose icon scores {!max_icon_score} or less. *)

val max_icon_score : float
(** 0.05. *)

val icon_scores : Effects.measurements -> float list
(** Each tile's icon score, row by row, for a log line (1 for a missing probe).
*)
