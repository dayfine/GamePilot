(** Reader: wild Pokémon standing on a grass meadow, seen from the overworld
    camera (Area Zero's crater floor). GamePilot's own; the fork finds its way
    there with a trained object detector instead.

    One [core.find@1] probe over the whole frame, its ranges read as HSV: the
    orange to yellow of the meadow's herd (Girafarig, Raichu, Pawmo, about hue 8
    to 62 degrees, saturated), each blob with the share of the ring around it
    that is grass. On console A's drive of 2026-12-14 the Pokémon nearest the
    player scored 0.72 or more (0.59 with the colours shifted), against a floor
    of 0.4. Not found: dark or pale Pokémon (Corviknight, Venomoth, Chansey),
    and the herd's far ones under 100 pixels. A companion standing beside the
    player can read as one (an orange glove or shorts over grass), so a caller
    acts on sightings while running, when companions trail out of view. *)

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
    minimap's corner and the frame's bottom rows. None when the probe is
    missing. *)

val feet : sighting -> float * float
(** Where the Pokémon stands: its box's bottom centre. *)
