(** Reader: wild Pokémon of the herd's colour (Girafarig, Raichu, Pawmo: orange
    to yellow) standing on Area Zero's grass, seen from the overworld camera.
    GamePilot's own; the fork uses a trained object detector there.

    Not found: dark or pale Pokémon (Corviknight, Venomoth, Chansey) and far
    ones under 100 pixels. A companion standing beside the player can read as
    one, so a caller acts on sightings while running, when companions trail out
    of view. *)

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
    ringed by grass, outside the player's own place at screen centre, the
    minimap, a subtitle's name bar and the frame's bottom rows. None when the
    probe is missing. *)

val feet : sighting -> float * float
(** Where the Pokémon stands: its box's bottom centre. *)

val on_ground : Wire.Blob_find.blob -> bool
(** Whether a blob lies where a wild Pokémon can show: outside the player's own
    place at screen centre, the minimap, a subtitle's name bar and the frame's
    bottom rows. *)

val sighting_of : Wire.Blob_find.blob -> sighting
(** A blob's box as a sighting. *)
