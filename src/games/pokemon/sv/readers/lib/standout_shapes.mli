(** What a search for coloured pieces finds, joined into shapes: the coloured
    pieces that touch, their box, and how much of it is each colour. *)

type box = { left : float; right : float; top : float; bottom : float }
(** Pixels of the 1920x1080 frame. *)

val width : box -> float
(** Across. *)

val height : box -> float
(** Down. *)

val inside : box -> Wire.Blob_find.blob -> bool
(** Whether a piece's middle is in the box. *)

val touch : box -> box -> bool
(** They lie as close as the pieces of one Pokémon. *)

val box_around : Wire.Blob_find.blob -> Wire.Blob_find.blob list -> box
(** The box of a piece and the others. *)

val pixels : Wire.Blob_find.blob -> float
(** How many it found. *)

val pixels_of_all : Wire.Blob_find.blob list -> float
(** How many they found together. *)

type range = { low : float; high : float }
(** What a shape's measure may be, both ends included. *)

val within : range -> float -> bool
(** Whether a measure is in the range. *)

val text : Wire.Blob_find.blob list -> box option
(** The box round all that may be letters of subtitles or a prompt: the small
    pale pieces in their rows. *)

(** Which pieces count in the rows of subtitles and prompts. *)
type low_rows =
  | Taller_than_letters  (** those that no letter is as tall as *)
  | Not_text of box option
      (** all but those that touch the {!text}; one that the [Warm] filter found
          counts there too *)

val usable : low_rows -> Wire.Blob_find.blob -> bool
(** Not a whole backdrop's or the minimap's, nor one that {!low_rows} leaves
    out. *)

val joined : Wire.Blob_find.blob list -> Wire.Blob_find.blob list list
(** Those that touch, together. *)

type colours = {
  warm : float;
  red : float;
  pink : float;
  vivid_blue : float;
  soft_blue : float;
  pale : float;
  violet : float;
  wall_paint : float;
}
(** The share of a shape's pixels that each filter found, in the probe's order.
    The violet ones are among the soft blue and pale, and the wall paint's among
    the warm, so they only add a share. *)

type shape = {
  box : box;
  colours : colours;
  solid : float;  (** its pixels over its box's *)
  best_ring : float;  (** the most ground round any piece *)
  ringed : float;  (** the ground round every piece, over the box's outline *)
  warm_beside : float;
      (** the warm pixels within 200 px of the box and not in it *)
  most_warm_beside : float;  (** those of the largest piece there *)
  paint_beside : float;  (** those of the walls' paint among them *)
  beam : bool;  (** a column of light, as stands over an item *)
}
(** One thing that stands out from the ground. *)

val shapes : ?near:bool -> Wire.Blob_find.blob list -> shape list
(** The {!usable} blobs, joined. In the rows of subtitles, [near] takes those
    {!Taller_than_letters}, and otherwise those that are {!Not_text}. *)

val light_violets : Wire.Blob_find.blob list -> Wire.Blob_find.blob list list
(** The light violet pieces alone, those that touch together: {!shapes} has a
    Venomoth before shaded rock or path as one shape with it. *)
