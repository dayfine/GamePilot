(** The walking camera on Area Zero's overworld, fitted to tracks of Pokémon the
    player ran at: where a sighting stands on the ground. Distances are seconds
    of running. *)

type pokemon = {
  ahead : float;  (** along the camera's view from the player *)
  side : float;  (** to the right of it *)
}
(** Where a Pokémon stands on the ground, from the player. *)

val ground_position : Sv_readers.Overworld_pokemon.sighting -> pokemon option
(** Where a sighting stands: by its feet's row on level ground, kept within the
    depths its height on screen allows (one on lower or higher ground is drawn
    too low or too high). Good to about a tenth within 4 s ahead. *)

val radians : float -> float
(** Degrees to radians. *)
