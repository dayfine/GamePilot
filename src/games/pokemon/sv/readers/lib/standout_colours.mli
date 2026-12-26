(** Colours {!Standout_pokemon}'s probe looks for. Its list of colour filters
    starts with the plain ones, whose touching pieces are joined into one shape
    of several colours ({!Standout_shapes.shapes}). After them come those looked
    at by themselves: strong colours that are enough to tell a body, and two
    that tell what is no Pokémon ({!olive}, {!wall_paint}). A number here is a
    colour's place in that list. *)

val red : int
(** The player's pack, and the redder parts of people and Pokémon. *)

val pink : int
(** A Flamigo's body in the shade. A plain colour, as a person's clothes and
    skin have it too. *)

val light_violet : int
(** The body of a Venomoth, an Espeon or a Chansey ({!Violet_body}). *)

val yellow : int
(** A Raichu's or a Girafarig's body. *)

val orange : int
(** A Volcarona's wings. *)

val light_blue : int
(** A Golduck. *)

val hot_pink : int
(** A Flamigo. *)

val olive : int
(** Arven's pack, never a Pokémon. *)

val wall_paint : int
(** A research station's yellow walls; also the edges of a yellow Pokémon. *)

val vivid : Wire.Blob_find.filter list
(** The filters of {!yellow} to {!olive}, in that order (OpenCV 8-bit HSV). *)
