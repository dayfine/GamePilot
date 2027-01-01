(** The wild Pokémon of Area Zero's open ground, on grass in sun or shade, and
    those of a strong colour ({!Vivid_body}) on bare ground too, for
    {!Standout_pokemon}. {!Overworld_pokemon} knows one sunlit yellow; this one
    takes whatever is not grass-coloured, joins the pieces that touch, and keeps
    a shape that is ringed by grass, solid, and coloured as no companion, rock,
    tree or flower is. *)

(** What a shape's colours say it is. *)
type kind =
  | Warm  (** yellow to orange, a fifth or more: Girafarig, Raichu *)
  | Dark_blue  (** deep blue, wider than a person: Corviknight *)
  | Red_and_white  (** red with pale parts: Braviary *)
  | Violet  (** pale violet to pink: Venomoth, Espeon, Chansey *)
  | Vivid  (** a strong colour before anything plain: {!Vivid_body} *)

type sighting = { kind : kind; at : Overworld_pokemon.sighting }
(** One Pokémon, and where. *)

val stands_out : Standout_shapes.shape -> bool
(** It stands on the grass as a Pokémon may, by its place, size and the grass
    round it, whatever its colours. {!seen} also takes smaller orange ones. *)

val least_paint_of_beside : float
(** The least of the yellow beside a piece of a station's wall that is paint. *)

val seen : Wire.Blob_find.blob list -> sighting list
(** Every wild Pokémon among what the {!area}'s search found, in any order. *)

val area : Standout_pokemon.area
(** The lawns, as {!Standout_pokemon} reads them. Doubtful is whatever stands
    out low in the picture with some grass round it, but not in the player's
    place. *)
