(** Choosing a TM or HM in the open TM Case, its list read from the top the way
    {!Bag_items} reads a pocket: the first five rows by their screen row, then
    each one tap further on the bottom row as the list scrolls under a cursor
    that stops on the window's fourth row
    ({!Frlg_menu_cursor.List_menu_scroll}). Once the move's row shows, DOWN
    until the cursor is on it (taps from the top are the cursor's list row: the
    list does not wrap), then A on it and A on USE.

    The fork's [ScreenTeachActions::open_row] (AutoStory/
    PokemonFRLG_AutoStoryTeachScreens.cpp) reads the arrow's row after each tap
    and taps toward the name's row. GamePilot has no TM Case arrow reader yet,
    so it counts the taps instead, as the bag does; its scan reads one more row
    per tap rather than the whole window. *)

type game_steps = {
  tap_down : int -> unit;  (** [n] DOWN taps; none for [n <= 0] *)
  read_row : int -> string option;
      (** the move's slug (["waterfall"]) a shown row (0..4) reads; [None] for
          CLOSE, a blank row or a row that does not read *)
  choose : unit -> unit;  (** A on the cursor's row, then A on USE *)
}
(** What choosing reads and does in the TM Case. *)

val window : Frlg_menu_cursor.List_menu_scroll.window
(** Five rows shown, the cursor stopping on the fourth (row 3): four DOWNs from
    HM01 scroll the list one row, with the arrow on HM07. *)

val max_list_rows : int
(** Rows read before the move counts as absent: the 8 HMs, 50 TMs and CLOSE. *)

(** Where {!find} found the move. *)
type found =
  | Found of { index : int; row : int }
      (** its list row (from 0) and the window row it shows on *)
  | Absent  (** not in the case *)

val find : game_steps -> string -> found
(** From the list's top: the move's list row ([index], from 0) and the window
    row it shows on, read as above, the cursor left where the reading left it;
    [Absent] when {!max_list_rows} rows go by without it. A row that does not
    read is passed over: CLOSE and blank rows read as none. *)

val choose : game_steps -> string -> (int, string) result
(** {!find}, then the cursor onto the move and the move chosen; its list row.
    [Error] when the move is not in the case. *)
