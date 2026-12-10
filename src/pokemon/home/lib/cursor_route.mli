(** The cursor's way to a whole-box selection on Pokémon HOME's box screen
    (Green Multi-Select), planned from where the cursor reads. GamePilot's own:
    the cursor's columns are a ring of 12, HOME's columns 0 to 5 then the game's
    0 to 5, wrapping both ways (HOME's column 5 Right is the game's column 0,
    HOME's column 0 Left the game's column 5), the row kept; rows do not wrap. A
    whole box is selected from either top corner: A on row 0 column 0, Right 5
    times, Down 4 times, A; or A on row 0 column 5, Left 5 times, Down 4 times,
    A. Either way the held group sits at the box's row 0 column 0. *)

(** The top corner a whole-box selection starts from. *)
type corner =
  | Top_left  (** row 0 column 0 *)
  | Top_right  (** row 0 column 5 *)

type t = {
  corner : corner;  (** where the selection starts *)
  route : Wire.button list;  (** Up and Left or Right, to the corner *)
  selection : Wire.button list;  (** {!selection} of the corner *)
}
(** A planned route and its selection. *)

val corner_slot : Box_view.pane -> corner -> Box_view.slot
(** The corner's slot on the pane. *)

val selection : corner -> Wire.button list
(** A, Right (from {!Top_left}) or Left 5 times, Down 4 times, A. *)

val to_slot : from:Box_view.slot -> target:Box_view.slot -> Wire.button list
(** From the cursor's slot to any slot: Up or Down once per row, then the
    shorter way round the ring. *)

val plan : from:Box_view.slot -> pane:Box_view.pane -> t
(** From the cursor's slot to the top corner of [pane] with the fewest presses
    (Up once per row, then the shorter way round the ring); {!Top_left} on a
    tie. *)
