(** A wild Pokémon's place in the walking camera's view on Area Zero's overworld
    ({!Sv_walk_live.Tilted_camera} measures it). Distances are seconds of
    running. *)

type pokemon = {
  ahead : float;  (** along the camera's view from the player *)
  side : float;  (** to the right of it *)
}
(** Where a Pokémon stands on the ground, from the player. *)

val radians : float -> float
(** Degrees to radians. *)
