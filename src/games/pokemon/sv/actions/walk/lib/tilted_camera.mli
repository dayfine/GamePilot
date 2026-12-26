(** The walking camera at the tilt a walk carries: where a sighting stands on
    the ground, for the tilt the camera has. The tilt differs from walk to walk
    and moves a Pokémon's place by more than its distance. Distances are seconds
    of running; GamePilot's own. *)

type pokemon = Overworld_camera.pokemon = {
  ahead : float;  (** along the camera's view from the player *)
  side : float;  (** to the right of it *)
}
(** Where a Pokémon stands on the ground, from the player. *)

type view = {
  behind : float;  (** the camera behind the player *)
  height : float;  (** the camera over the player's feet *)
  pitch_deg : float;  (** down positive *)
}
(** The camera's geometry. *)

val view : tilt:float -> view
(** The follow camera at this tilt: it stands higher and farther back the more
    it looks down. *)

val ground_position :
  tilt:float -> Sv_readers.Overworld_pokemon.sighting -> pokemon option
(** Where a sighting stands, the camera tilted down by [tilt] degrees: by its
    feet's row on level ground, kept within the depths its height on screen
    allows (one on lower or higher ground, or in the air, is drawn too low or
    too high). *)

val on_ground : tilt:float -> float * float -> pokemon option
(** Where the ray through a pixel of the 1920x1080 frame meets level ground;
    none when it does not come down. *)

val at_depth : tilt:float -> float -> float -> pokemon
(** [at_depth ~tilt u depth] stands in this column of the 1920x1080 frame, so
    deep in the view, whatever the ground does there. *)
