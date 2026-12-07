(** Reader: Pokémon HOME's screens before and after the boxes, on the whole
    1080p frame (a Traditional Chinese UI).

    - The main menu (主選單): its orange 寶可夢 button fills over 0.45 of (1075, 238,
      653, 130) (red over 210, green 121 to 204, blue under 60): 0.67 on the
      menu, 0.03 at most elsewhere.
    - The bottom banner (logging in, saving, saved): a white strip along its top
      (307, 864, 1306, 22), and whether each of its two text lines (288, 896,
      864, 49) and (288, 967, 864, 54) holds text (stddevs summing to 60 or
      more; a blank line reads 0, a line of text 136 at least). "Saving"
      (正在儲存紀錄……/請勿關閉) is two lines and "saved" (已確實儲存紀錄了！) is taken to be one, a
      guess with no capture.
    - The game list (請選擇要連動的遊戲軟體): a 3x3 grid of 194 px tiles from (1046, 344),
      267 across and 222 down. The page is light above the game's card ((100,
      200, 800, 40): means summing to 400 or more, stddevs to 30 or less); the
      cursor's tile has the orange frame along its top (1.00 of the strip; 0.00
      on the others), and a game's tile shows its icon (a
      [core.template_match@1] probe per tile, the icon's middle 134 px).
    - The message box (a message waiting for A, such as the warning that Pokémon
      marked "?" reach fewer games once saved): the bottom banner with a teal ▼
      bobbing at its right end. A [core.line_shares@1] probe over (1750, 950,
      90, 100) counts teal (green over 150, over red by 60, blue over red by 40;
      the arrow is (95, 219, 199)) row by row. The arrow's marked rows (0.05 or
      more) run about 26 px, widest near the top (its first row 0.93 of the
      widest) down to 0.13 of it at the tip. An arrow: a run of 24 to 30 rows,
      its first row 0.8 of the widest or more and its last 0.3 or less. The
      loading ball that logging in and saving show in the same place reads 19 to
      62 rows, its first row 0.54 of the widest at most, so a first-row limit of
      0.5 would take it for the arrow. *)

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
