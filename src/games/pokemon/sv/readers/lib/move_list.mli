(** Reader: the move lists of SV's summary, the remember list (A, then
    "Remember" on the moves page) and the forget list (the four moves and the
    new one, marked NEW, when a fifth is learned): a navy panel at the left with
    five rows, the cursor's row a yellow bar, and a grey panel at the right. The
    cursor's row is told by a strip of its bar between the type icon and the
    move's name (x 222 to 231), the rows 81.5 px apart from y 240; the forget
    list by the red NEW mark of its last row (x 612 to 624, y 588 to 603). Reads
    no text: any language. *)

(** Which list shows. *)
type kind =
  | Remember_list  (** The moves the member can remember. *)
  | Forget_list  (** Its four moves and the new one, the cursor on a move. *)

type t = {
  kind : kind;  (** The list. *)
  cursor : int;
      (** The cursor's row on screen, 0 to 4 from the top (the remember list
          scrolls, so not the row in the list). *)
  cursor_icon : Wire.rgb option;
      (** The colour of the cursor's row's type icon ({!Type_icon.read}). *)
}
(** A move list on screen. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The rows' strips and type icons, the right panel and the NEW mark. *)

val read : Effects.measurements -> t option
(** The list, when the right panel is solid light grey and one row's strip is
    yellow ({!Menu_colors.yellow}) with the others navy
    ({!Menu_colors.dark_blue}); [None] on any other screen. *)
