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
(** The box's state: the band solid teal, or solid light grey with its channels
    within 18 of each other (not blue-white snow), finished when its arrow's box
    is 8% white (teal) or 5% navy (grey). The limits are in the .ml. *)

val grey_box : Effects.measurements -> bool
(** A person's light grey box shows, printing or finished: its band alone, as
    {!read} reads it. A fade to black passes {!read}'s teal test on its way down
    (bands of (7, 24, 28) on Blueberry's black screens), never this. *)
