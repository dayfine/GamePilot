(** Finds an item in the bag's open pocket by reading the list's rows from the
    top, scrolling past the first six. *)

val shown_rows : int
(** Rows the list shows: 6. *)

val scroll_row : int
(** The window row the cursor stops on going down: 3. *)

val max_list_rows : int
(** More rows than any pocket lists. *)

val cancel : string
(** The list's last row, ["CANCEL"]: English only. *)

type game_steps = {
  read_row : int -> string option;  (** the name on a screen row, from 0 *)
  tap_down : int -> unit;  (** that many DOWN taps *)
  wait_reread : unit -> unit;  (** a moment before a row is read again *)
}
(** What the search reads and presses in the open bag. *)

(** Where the item is, or why it was not found. *)
type found =
  | Found of { index : int; row : int }
      (** its place in the list and on the screen, from 0 *)
  | Absent  (** the list ended without it *)
  | Unread  (** a row did not read *)

val taps_to_reveal : int -> int
(** Taps from the list's top before list row [k] (from 0) shows on the screen's
    bottom row: 0 while [k] is one of the first six, else [k - 2]. pokefirered's
    list_menu.c stops the cursor on the fourth row and moves the list under it.
*)

val find : game_steps -> string -> found
(** From the list's top. After a scroll the bottom row is read again while it
    shows no name or still the one above, so no item is passed unread. *)

val names : game_steps -> string list option
(** Every name in the list, from its top down to CANCEL (left out), rows read as
    {!find} reads them; [None] when a row did not read. *)
