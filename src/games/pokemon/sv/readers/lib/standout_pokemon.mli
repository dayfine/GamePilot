(** Reader: wild Pokémon that stand out from the ground around them, in one
    {!area} of Area Zero at a time. GamePilot's own; the fork uses a trained
    object detector there. What the ground looks like and what else stands on it
    is the area's to say ({!Standout_lawn}). Read it only where
    {!Overworld.shown} holds. *)

type area = {
  id : string;  (** the probe's *)
  search : (Wire.Blob_find.params, string) result;
      (** the colours to find, and the ground they are found on *)
  pokemon : Wire.Blob_find.blob list -> Overworld_pokemon.sighting list;
      (** those among all that was found, in any order *)
  doubtful : Wire.Blob_find.blob list -> Overworld_pokemon.sighting list;
      (** what may be one, people and stones too *)
}
(** One kind of place to read. *)

val probes : area -> picture:Wire.box -> Wire.probe_spec list
(** The area's colours over the whole frame. *)

val looked : area -> Effects.measurements -> bool
(** Whether the frame was searched for this area's Pokémon. *)

val sightings : area -> Effects.measurements -> Overworld_pokemon.sighting list
(** Every wild Pokémon in view, nearest (lowest on screen) first; none when the
    frame was not {!looked} at. *)

val doubtful : area -> Effects.measurements -> Overworld_pokemon.sighting list
(** What may be a Pokémon, people and stones too: too little to believe one by,
    enough to say that one known to be there still is. In any order. *)
