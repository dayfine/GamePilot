(** The white walls of a station's huts, and the light blue stripe under their
    roofs, for {!Station_huts}, which tells a row of huts from other white
    patches. GamePilot's own. *)

type row = {
  left : float;
  right : float;
  top : float;
  feet : float;
  walls : int;
}
(** One wall or several side by side, in pixels of the 1920x1080 frame. *)

val high : row -> float
(** From its top to its feet. *)

val wide : row -> float
(** From its left to its right end. *)

val whole : row -> bool
(** Its top is in the picture: one that the picture's top cuts may be a rock. *)

type light
(** How the walls are lit, which gives their colours. *)

val sun : light
(** White walls in the sun. *)

val shade : light
(** Blue-grey walls in a cliff's shade. *)

val between_walls : light -> float
(** At most so much lies between two walls of a row, of the higher one's height.
    In shade a lamp lights the wall with the door, which is then missing. *)

(** Where walls are looked for. *)
type part =
  | Everywhere  (** the picture's whole width *)
  | Left_of_head
      (** up to the player's head, which hides what stands straight ahead *)
  | Right_of_head  (** from the head on *)

val head_left : int
(** The column where the player's head begins. *)

val head_right : int
(** The column where it ends. *)

val looked_at : int
(** So many rows from the picture's top are looked at. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The walls in each light and part, and the stripes. They need a daemon of
    protocol v1.36. *)

val walls : Effects.measurements -> light -> part -> row list
(** The upright patches of the walls' colour with grass at their feet, from left
    to right. A white rock in the grass is one too. *)

val striped : Effects.measurements -> light -> row -> float
(** The share of the row's columns with the stripe near their top. *)
