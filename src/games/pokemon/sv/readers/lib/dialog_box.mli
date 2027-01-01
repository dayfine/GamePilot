(** Reader: SV's dialog box at the bottom middle of the frame, dark teal for a
    system message, light grey for a person's
    (Inference/Dialogs/PokemonSV_DialogDetector.cpp), as colour reads of a band
    below its text. It differs from the fork in counting the arrow's colour, not
    finding its shape, and in checking the box's edges only when it is grey and
    {!edge_probes} were asked for. The map app's white footer reads as grey: a
    reader of both screens asks {!Map_screen} first. *)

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
