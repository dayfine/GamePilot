(** Reader: where the cursor is in the Easy Chat editor's lower panel (the mail
    editor, pokefirered easy_chat_2.c and easy_chat_3.c): the group grid's red
    rectangle, or the word list's arrow. Not in the fork, which never writes a
    message. The names and words are read by
    {!Frlg_text.Text_lines.easy_chat_group_cell} and
    {!Frlg_text.Text_lines.easy_chat_word_cell}. *)

type cell = { row : int; col : int }
(** A shown row (0..3, top first) and column (0 left, 1 right). *)

val probes : Wire.probe_spec list
(** The group rectangle's eight edge boxes and the word arrow's eight boxes. *)

val red : Color_count.range
(** The rectangle's red: red 180..255, green and blue 0..125. Headroom on the
    mGBA frames: red 239 and 255 (59 over the floor), green and blue 82 and 0
    (43 under the ceiling). *)

val min_red_share : float
(** 0.15 of an edge box red: the rectangle's left edge, one pixel of the box's
    four columns (x 16-19, wide for a capture a pixel off), fills 0.25 of it on
    mGBA, a box off the rectangle 0. *)

val group_cell : Effects.measurements -> cell option
(** The grid cell in the red rectangle: the only edge box at least
    {!min_red_share} red; [None] with none or several (no grid). *)

val word_cell : Effects.measurements -> cell option
(** The word list cell with the arrow ({!Cursor_column.row} over the eight
    boxes, row by row); [None] with no clear arrow (no list). *)
