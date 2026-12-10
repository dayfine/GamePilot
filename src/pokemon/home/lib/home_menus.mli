(** Reader: Pokémon HOME's screens before and after the boxes, on the whole
    1080p frame (a Traditional Chinese UI): the main menu (its orange 寶可夢
    button), the bottom banner (logging in, saving, saved) and how many text
    lines it holds, the game list's 3x3 grid of tiles (the cursor's orange
    frame, each game's icon), and the message box (the banner with a teal ▼
    bobbing at its right end, waiting for A). *)

val probes : game_icon:Effects.template_hash -> Wire.probe_spec list
(** Every probe, with the game's icon template for the game list. *)

val main_menu : Effects.measurements -> bool
(** Pokémon HOME's main menu shows. *)

(** The bottom banner. *)
type banner =
  | No_banner  (** no bar at the bottom *)
  | Blank  (** the white bar, no text (between login lines) *)
  | One_line
      (** text on the first line only: the saved banner, or a banner typing its
          first line *)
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
