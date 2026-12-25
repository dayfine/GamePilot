(** The census's way to SUMMARY in a box Pokémon's menu under MOVE POKéMON
    ({!Frlg_readers.Pc_move_menu}). Pure. *)

type t = {
  row : int;  (** From 0, MOVE. *)
  label : string option;  (** The row's text, when read. *)
}
(** The menu on screen, by its arrow. *)

(** What to do about the menu. *)
type answer =
  | Open_summary  (** The arrow is on SUMMARY, read as such: A. *)
  | Press_down  (** On MOVE, a row above it. *)
  | Unread  (** The row did not read yet: look again. *)
  | Not_shown  (** No menu yet: look again. *)
  | Refused of string  (** Why no press is safe. *)

val answer :
  menu_looks:int ->
  waits:int ->
  t option ->
  Frlg_readers.Pc_screen.screen ->
  answer
(** After [menu_looks] unread looks and [waits] without a menu. A goes in on
    SUMMARY and on no other row: MOVE's would pick the Pokémon up. *)
