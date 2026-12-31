(** Reader: SV's dialog box at the bottom middle of the frame (1080p), the
    fork's dialog box and its arrow
    (Inference/Dialogs/PokemonSV_DialogDetector.cpp) as colour reads. A system
    message's box is dark teal (the options' save prompt and the save's
    messages), a person's light grey. A band along its bottom, below a second
    line's descenders, reads (20, 40, 45) or about (241, 241, 241) with no
    spread. Once the text has printed, the teal box's advance arrow is 16 to 18%
    white and the grey box's 12% navy; before, none.

    Where it differs: the fork finds the arrow by its shape; this counts its
    colour. The fork always checks the box's edges; this checks a grey box's,
    and only for who asks for {!edge_probes}. The grey band also reads on the
    map app's white footer, so a reader of both screens asks {!Map_screen}
    first. *)

(** The dialog box's state. *)
type t =
  | No_dialog  (** No dialog box. *)
  | Printing  (** A box without its advance arrow: text printing or saving. *)
  | Finished  (** A box with its advance arrow: A or B goes on. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The band's colour and the arrows' white and navy counts. *)

val edge_probes : picture:Wire.box -> Wire.probe_spec list
(** The colours of the strips across the box's top and bottom edges. Asked for
    with {!probes} where a wild Pokémon may come close to the camera: a white
    one fills the band as a grey box does, and these strips evenly, as no box
    does. *)

val read : Effects.measurements -> t
(** The box's state: the band solid teal, or solid light grey with its channels
    within 18 of each other (not blue-white snow) and its edges uneven, finished
    when its arrow's box is 8% white (teal) or 5% navy (grey). Edges that were
    not asked for refuse nothing. The limits are in the .ml. *)

val grey_box : Effects.measurements -> bool
(** A person's light grey box shows, printing or finished: its band and edges,
    as {!read} reads them. A fade to black passes {!read}'s teal test on its way
    down (bands of (7, 24, 28) on Blueberry's black screens), never this. *)
