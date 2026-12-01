(** Reader: SV's dialog box, dark teal at the bottom middle of the frame
    (console A, English, 2026-11-30, 1080p: the options' save prompt and the
    save's messages). A band along its bottom (x 540 to 1340, y 948 to 963,
    below a second line's descenders, which reach y 940) reads (20, 40, 45) with
    no spread; its advance arrow (x 1382 to 1416, y 920 to 952) is 16 to 18%
    white once the text has printed, none before. *)

(** The dialog box's state. *)
type t =
  | No_dialog  (** No dialog box. *)
  | Printing  (** A box without its advance arrow: text printing or saving. *)
  | Finished  (** A box with its advance arrow: A or B goes on. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The band's colour and the arrow's white count. *)

val read : Effects.measurements -> t
(** The box's state: the band teal (red 50 at most, green 15 to 70, blue 20 to
    75, stddevs summing to 8 at most: 1.2 to 2.9 on console A's dialogs, 16 on a
    dark blue background behind the main menu), with the arrow when 8% of it is
    white. *)
