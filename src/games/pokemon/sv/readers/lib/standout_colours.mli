(** The strong colours {!Standout_pokemon}'s probe looks for after its first
    ones: where each stands in the probe's filters, and the filters. *)

val pink : int
(** Of the first ones: a Flamigo in the shade, but also a person's red. *)

val light_violet : int
(** The last of the first ones. *)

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
(** {!yellow} to {!olive}, in order (OpenCV 8-bit HSV). *)
