(** Reader: wild Pokémon seen from the overworld camera on Area Zero's grass, by
    Girafarig's yellow. GamePilot's own; the fork uses a trained object detector
    there. The centred player sprite is left out. *)

type sighting = {
  x : float;
  y : float;
  w : float;
  h : float;
  grass : float;
      (** how much of what is round it, or right under it, is the ground *)
}
(** One Pokémon's bounding box in pixels of the 1920x1080 frame. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The herd-colour probe over the whole frame. *)

val sightings : Effects.measurements -> sighting list
(** The Pokémon in view, nearest (lowest on screen) first: the probe's blobs
    ringed by grass, outside the player sprite, the minimap, a subtitle's name
    bar and the bottom rows' prompts. None when the probe is missing. *)

val feet : sighting -> float * float
(** Where the Pokémon stands: its box's bottom centre. *)

val on_ground : Wire.Blob_find.blob -> bool
(** Whether a blob lies where a wild Pokémon can show: outside the minimap, a
    subtitle's name bar, and not starting in the bottom rows. *)

val is_pokemon : Wire.Blob_find.blob -> bool
(** Whether a blob of the herd probe reads as a wild Pokémon: ringed by grass,
    not a bar, outside the player sprite, and {!on_ground}. *)

val sighting_of : Wire.Blob_find.blob -> sighting
(** A blob's box as a sighting. *)
