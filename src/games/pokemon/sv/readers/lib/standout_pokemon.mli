(** Reader: wild Pokémon that stand out from the grass around them, in sun or
    shade, on Area Zero's open ground. GamePilot's own; the fork uses a trained
    object detector there. {!Overworld_pokemon} knows one sunlit yellow; this
    one takes whatever is not grass-coloured, joins the pieces that touch, and
    keeps a shape that is ringed by grass, solid, and coloured as no companion,
    rock, tree or flower is. Read it only where {!Overworld.shown} holds. *)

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
    round it, whatever its colours. *)

val least_warm : float
(** The least share of a yellow Pokémon's shape that is yellow or orange. *)

val most_paint : float
(** The most of that share that may be of a station wall's paint. *)

val least_paint_of_beside : float
(** The least of the yellow beside a piece of a station's wall that is paint. *)

val probe_id : string
(** The probe a frame that was looked at carries. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The stand-out colours over the whole frame. *)

val seen : Effects.measurements -> sighting list
(** Every wild Pokémon in view, nearest (lowest on screen) first; none when the
    probe is missing. *)

val sightings : Effects.measurements -> Overworld_pokemon.sighting list
(** {!seen}, the boxes alone. *)

val doubtful : Effects.measurements -> Overworld_pokemon.sighting list
(** Whatever stands out low in the picture, companions too: too little to
    believe a Pokémon by, enough to say that one known to be there still is. *)

val blobs : Effects.measurements -> Wire.Blob_find.blob list
(** The coloured pieces the probe found, for {!Player_pack}. *)
