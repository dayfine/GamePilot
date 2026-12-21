(** Reader: wild Pokémon of the herd's colour (Girafarig's yellow) standing on
    Area Zero's grass, seen from the overworld camera. GamePilot's own; the fork
    uses a trained object detector there.

    The colour range leaves out Scarlet's uniform orange, so the player and the
    friends who walk along do not read, and a Pokémon dead ahead, which shows
    beside the player's own figure, does.

    Not found: dark or pale Pokémon (Corviknight, Venomoth, Chansey), the red
    orange ones (Raichu), and far ones under 100 pixels. *)

type sighting = {
  x : float;
  y : float;
  w : float;
  h : float;
  grass : float;  (** the share of the ring around the box that is grass *)
}
(** One Pokémon's bounding box in pixels of the 1920x1080 frame. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The herd-colour probe over the whole frame. *)

val sightings : Effects.measurements -> sighting list
(** The Pokémon in view, nearest (lowest on screen) first: the probe's blobs
    ringed by grass, outside the minimap, a subtitle's name bar and the bottom
    rows' prompts. None when the probe is missing. *)

val feet : sighting -> float * float
(** Where the Pokémon stands: its box's bottom centre. *)

val on_ground : Wire.Blob_find.blob -> bool
(** Whether a blob lies where a wild Pokémon can show: outside the minimap, a
    subtitle's name bar, and not starting in the bottom rows. *)

val is_pokemon : Wire.Blob_find.blob -> bool
(** Whether a blob of the herd probe reads as a wild Pokémon: ringed by grass,
    not a bar, and {!on_ground}. *)

val sighting_of : Wire.Blob_find.blob -> sighting
(** A blob's box as a sighting. *)

val cave_probes : picture:Wire.box -> Wire.probe_spec list
(** Ground-contrast probe ([sv.cave_pokemon]) for wild Pokémon on Area Zero's
    blue cave stone (warm tan/yellow, pink Scream Tail, violet Glimmet/Glimmora,
    excluding the centred player box). *)

val cave_sightings : Effects.measurements -> sighting list
(** Wild Pokémon ringed by blue cave stone, nearest first. *)
