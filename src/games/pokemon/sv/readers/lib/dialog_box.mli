(** Reader: SV's dialog box at the bottom middle of the frame (console A,
    English, 2026-11-30, 1080p), the fork's DialogBoxDetector and its arrow
    (Inference/Dialogs/PokemonSV_DialogDetector.cpp) as colour reads. A system
    message's box is dark teal (the options' save prompt and the save's
    messages), a person's light grey (Mom, Clavell). A band along its bottom (x
    540 to 1340, y 948 to 963, below a second line's descenders, which reach y
    940) reads (20, 40, 45) or about (241, 241, 241) with no spread. Once the
    text has printed, the teal box's advance arrow (x 1382 to 1416, y 920 to
    952) is 16 to 18% white; the grey box's, lower (x 1384 to 1416, y 920 to
    962), 12% navy (about (40, 80, 110)); before, none.

    Where it differs: the fork finds the arrow by its shape; this counts its
    colour. The grey band also reads on the map app's white footer, so a reader
    of both screens asks {!Map_screen} first. *)

(** The dialog box's state. *)
type t =
  | No_dialog  (** No dialog box. *)
  | Printing  (** A box without its advance arrow: text printing or saving. *)
  | Finished  (** A box with its advance arrow: A or B goes on. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The band's colour and the arrows' white and navy counts. *)

val read : Effects.measurements -> t
(** The box's state: the band teal (red 50 at most, green 15 to 70, blue 20 to
    75, stddevs summing to 8 at most: 1.2 to 2.9 on console A's dialogs, 16 on a
    dark blue background behind the main menu) with the arrow when 8% of its box
    is white, or light grey ({!Menu_colors.light_grey}, its channels within 6 of
    each other and its stddevs summing to 8 at most: 3 at most on Mom's and
    Clavell's boxes, 16 or more on white stairs in the sun, about (240, 250,
    252)) with the arrow when 5% of its box is navy (red 90 at most, green 30 to
    140, blue 70 to 200). *)
