(** The walking camera at the tilt a walk carries: where a sighting stands on
    the ground, for the tilt the camera has. The tilt differs from walk to walk
    and moves a Pokémon's place by more than its distance. Distances are seconds
    of running; GamePilot's own. *)

type pokemon = Sv_avoid.Overworld_camera.pokemon = {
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
  ?downhill:bool ->
  tilt:float ->
  Sv_readers.Overworld_pokemon.sighting ->
  pokemon
(** Where a sighting stands, the camera looking down by [tilt] degrees: by its
    feet on level ground, or on ground that falls ahead of the player when
    [downhill] (false if not given), kept within the depths its height on screen
    allows. For feet {!on_ground} places nowhere, by its height alone. *)

val on_ground : ?downhill:bool -> tilt:float -> float * float -> pokemon option
(** Where the ray through a pixel of the 1920x1080 frame meets that ground; none
    when it does not come down to it, or too gently to tell where, or when the
    camera would stand under that ground. *)

val at_depth : tilt:float -> float -> float -> pokemon
(** [at_depth ~tilt u depth] is what shows in the frame's column [u], halfway
    down it, so deep in the view. *)
