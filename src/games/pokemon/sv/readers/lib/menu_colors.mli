(** The colours of SV's new-game menus (console A, 2026-11-30, 1080p): the
    yellow of a highlighted row or look (mean about (220 to 245, 192 to 194, 0
    to 26)), the dark blue behind the others (about (23 to 30, 44 to 53, 68 to
    89)) and the light grey inside a look's circle (about (225, 236, 234)). *)

val yellow : Switch.Solid_color.stats -> bool
(** Red 200 up, green 150 to 250, blue 80 at most. *)

val dark_blue : Switch.Solid_color.stats -> bool
(** Every channel under 110, blue over red by 20. *)

val light_grey : Switch.Solid_color.stats -> bool
(** Every channel 200 up, stddevs summing to 30 at most. *)

val slate : Switch.Solid_color.stats -> bool
(** The main menu's unhighlighted rows (about (70 to 81, 84 to 86, 89)): every
    channel under 110, blue within 60 of red (grey to blue, not brown; 46 over
    a dark blue background, console A 2026-11-30), stddevs
    summing to 40 at most. *)

(** A menu row's or look's reading. *)
type row =
  | Lit  (** {!yellow}: highlighted. *)
  | Dark  (** {!dark_blue}: not highlighted. *)
  | Other  (** Neither: not this menu. *)

val row : Switch.Solid_color.stats -> row
(** {!yellow}, {!dark_blue} or neither. *)

val only_lit : row list -> int option
(** The position of the one [Lit] among rows that are otherwise [Dark]; [None]
    when another reads [Other], or none or two are lit. *)

val lit_among :
  dark:(Switch.Solid_color.stats -> bool) ->
  Switch.Solid_color.stats list ->
  int option
(** {!only_lit} of the rows read {!yellow}, else [dark], else neither. *)
