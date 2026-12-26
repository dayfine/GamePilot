(** A station's huts far ahead, for a walk over open ground told only by its
    general direction: a row of white walls of about one height, side by side,
    with a light blue stripe under their roofs, on grass, in the sun or in a
    cliff's shade. It knows no place. GamePilot's own. *)

type t = Hut_walls.row = {
  left : float;
  right : float;
  top : float;
  feet : float;
  walls : int;  (** white walls told apart, at least 2 *)
}
(** The row of huts, in pixels of the 1920x1080 frame. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The walls, their stripes and the player's hair. They need a daemon of
    protocol v1.36. *)

val read : Effects.measurements -> edge:float option -> t option
(** The widest row of huts, or one whose middle the player's head hides. [edge]
    is where the grass ends ({!Grass_edge.read}): huts that stand clearly on
    this side of it are something else, and without it a row needs 3 walls and
    the stripe along most of its width. Huts cut by the picture's top may be
    missed. Nothing where the probes are missing. *)

val degrees_right : t -> float
(** The row's middle, in degrees right of the picture's middle. *)
