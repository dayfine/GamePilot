(** Sword and Shield's Options screen: the solid lavender header margin, the
    highlighted row's black bar across the seven visible slots, and the bright
    white active value column on that bar. *)

(** Which value column is highlighted on the active Options row. *)
type column =
  | Left  (** Leftmost option (Slow / On / Switch / Manual / Give / Regular). *)
  | Mid  (** Middle option (Normal on Text Speed). *)
  | Right
      (** Rightmost option (Fast / Off / Set / Automatic / Don't give /
          Inverted). *)

val visible_rows : int
(** Number of Options rows visible at once (7). *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Colour-stats probes for the lavender margin and the seven row bars, plus
    white-pixel probes for the three value columns of each row. *)

val shown : Effects.measurements -> bool
(** [true] when the Options screen is on screen. *)

val selected_row : Effects.measurements -> int option
(** Zero-based visible slot (0..6) of the black highlight bar, if shown. *)

val selected_column : Effects.measurements -> int -> column option
(** Active value column on visible slot [i] (0..6), if a bright white label
    shows in one of the three columns. *)
