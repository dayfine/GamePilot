(** The colours and outline of a wild Pokémon of each kind, as shares of its
    shape. *)

val any : Standout_shapes.range
(** Every number is within it. *)

val aspect : Standout_shapes.shape -> float
(** The box's width over its height. *)

type look = {
  warm_share : Standout_shapes.range;
  red_share : Standout_shapes.range;
  pink_share : Standout_shapes.range;
  reds : Standout_shapes.range;  (** red and pink together *)
  pink_of_red : Standout_shapes.range;  (** pink over red *)
  vivid : Standout_shapes.range;
  soft : Standout_shapes.range;
  pales : Standout_shapes.range;
  blues : Standout_shapes.range;  (** vivid and soft blue together *)
  pastel : Standout_shapes.range;  (** soft blue and pale together *)
  violets : Standout_shapes.range;
  paint_of_warm : Standout_shapes.range;
  aspect_of_box : Standout_shapes.range;
  tall : Standout_shapes.range;
  filled : Standout_shapes.range;
}
(** What a kind's shape is made of; the colours as shares of its pixels. *)

val orange_body : float
(** Of an orange or yellow body, but no person, at least this share is warm. *)

val least_warm : float
(** The least share of a yellow Pokémon's shape that is yellow or orange. *)

val most_paint : float
(** The most of that share that may be of a station wall's paint. *)

val warm_look : look
(** Yellow or orange. *)

val low_warm_look : look
(** Of one as low on the screen as a companion's shoes. *)

val red_and_white_look : look
(** Red or pink with white. *)

val dark_blue_look : look
(** Nearly all blue, some of it vivid. *)

val violet_look : look
(** Violet, of a usual size. *)

val small_violet_look : look
(** The same with some white: asked of a small one. *)

val large_violet_look : look
(** The same, larger on the screen. *)

val paint_of_warm : Standout_shapes.shape -> float
(** The walls' own yellow over all of its yellow. *)

val fits : Standout_shapes.shape -> look -> bool
(** Whether every share and the outline are within the kind's ranges. *)
