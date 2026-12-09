(** Reader: SV's dialog box at the bottom middle of the frame (1080p), the
    fork's dialog box and its arrow
    (Inference/Dialogs/PokemonSV_DialogDetector.cpp) as colour reads. A system
    message's box is dark teal (the options' save prompt and the save's
    messages), a person's light grey. A band along its bottom, below a second
    line's descenders, reads (20, 40, 45) or about (241, 241, 241) with no
    spread. Once the text has printed, the teal box's advance arrow is 16 to 18%
    white and the grey box's 12% navy; before, none.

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
    75, stddevs summing to 8 at most: under 3 on dialogs, 16 on a dark blue
    background behind the main menu) with the arrow when 8% of its box is white,
    or light grey ({!Menu_colors.light_grey}, its channels within 6 of each
    other and its stddevs summing to 8 at most: 3 at most on the boxes, 16 or
    more on white stairs in the sun) with the arrow when 5% of its box is navy
    (red 90 at most, green 30 to 140, blue 70 to 200). *)

val grey_box : Effects.measurements -> bool
(** A person's light grey box shows, printing or finished: its band alone, as
    {!read} reads it. A fade to black passes {!read}'s teal test on its way down
    (bands of (7, 24, 28) on Blueberry's black screens), never this. *)
