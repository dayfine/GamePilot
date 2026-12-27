(** The walking camera on Area Zero's overworld, fitted to tracks of Pokémon the
    player ran at: where a sighting stands on the ground. Distances are seconds
    of running. *)

type pokemon = {
  ahead : float;  (** along the camera's view from the player *)
  side : float;  (** to the right of it *)
}
(** Where a Pokémon stands on the ground, from the player. *)

type fit = {
  focal_px : float;  (** focal length, pixels of the 1920x1080 frame *)
  behind : float;  (** the camera behind the player, seconds of running *)
  pitch_deg : float;
  feet_row : float;  (** the player's feet's row *)
}
(** The camera's geometry. *)

val fit : fit
(** At {!Sv_rules.Camera_focal.full_hd_px}: 1.63 s behind, pitched 15.9 degrees
    down, the feet's row 870. *)

val ground_position : Sv_readers.Overworld_pokemon.sighting -> pokemon option
(** Where a sighting stands: by its feet's row on level ground, kept within the
    depths its height on screen allows (one on lower or higher ground is drawn
    too low or too high). Good to about a tenth within 4 s ahead. *)

val radians : float -> float
(** Degrees to radians. *)
