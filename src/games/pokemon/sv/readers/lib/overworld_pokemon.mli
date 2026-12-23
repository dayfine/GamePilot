(** Reader: wild Pokémon seen from the overworld camera in Area Zero, both on
    grass ({!probes}/{!sightings}, Girafarig's yellow) and on blue cave stone
    ({!cave_probes}/{!cave_sightings}, warm tan/yellow, pink Scream Tail, and
    violet Venomoth/Glimmet). GamePilot's own; the fork uses a trained object
    detector there. Both exclude the centred player sprite (head on grass, full
    body on cave stone). *)

type sighting = {
  x : float;
  y : float;
  w : float;
  h : float;
  grass : float;
      (** share of the ring around the box that matches the ground surface
          (grass for {!sightings}, blue cave stone for {!cave_sightings}) *)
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

val cave_probes : picture:Wire.box -> Wire.probe_spec list
(** Ground-contrast probe ([sv.cave_pokemon]) for wild Pokémon on Area Zero's
    blue cave stone (warm tan/yellow, pink Scream Tail, violet Glimmet/Glimmora,
    excluding the centred player box). *)

val cave_sightings : Effects.measurements -> sighting list
(** Wild Pokémon ringed by blue cave stone, nearest first. *)
