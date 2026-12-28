(** Which wild Pokémon a mark over the overworld stands for. GamePilot's own. *)

val under :
  Sv_readers.Alert_mark.mark ->
  Sv_readers.Overworld_pokemon.sighting list ->
  Sv_readers.Overworld_pokemon.sighting option
(** The Pokémon whose head a "!" stands over, of several the one whose middle is
    nearest; none when none was read there. *)

val under_curious :
  tilt:float ->
  Sv_readers.Overworld_pokemon.sighting list ->
  Sv_readers.Curious_mark.mark ->
  Sv_avoid.Overworld_camera.pokemon option
(** Where the Pokémon under a "?" stands, seen by the camera at this tilt, when
    none was read there; none when one was, as that one's own place is better.
*)
