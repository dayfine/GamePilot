(** The colours {!Standout_pokemon}'s probe looks for: the filters, and which
    one found a blob. *)

(** One colour, found by one filter. *)
type t =
  | Warm  (** Yellow and orange. *)
  | Red  (** A person's, or with white by it a Pokémon's. *)
  | Pink  (** A Flamigo in the shade, but also a person's red. *)
  | Vivid_blue  (** Full blue. *)
  | Soft_blue  (** Blue that is greyer. *)
  | Pale  (** White and near it. *)
  | Violet  (** Violet, and dark blue near it. *)
  | Light_violet  (** Only what is violet and light, as a Venomoth. *)
  | Yellow  (** A Raichu's or a Girafarig's body. *)
  | Orange  (** A Volcarona's wings. *)
  | Light_blue  (** A Golduck. *)
  | Hot_pink  (** A Flamigo. *)
  | Olive  (** Arven's pack, never a Pokémon. *)
  | Wall_paint
      (** A research station's yellow walls; also the edges of a yellow Pokémon.
      *)

val filters : Wire.Blob_find.filter list
(** All of them, in the probe's order. *)

val is : t -> Wire.Blob_find.blob -> bool
(** Whether this colour's filter found it. *)

val among : t list -> Wire.Blob_find.blob -> bool
(** Whether one of these did. *)
