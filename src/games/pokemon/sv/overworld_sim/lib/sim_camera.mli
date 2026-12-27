(** The game's follow camera in the simulated overworld: how the right stick
    moves it, where it stands and what it shows. The rules are the simulator's
    own, not {!Sv_motion.Motion}'s, by which a walk counts: a test of a walk's
    count would else prove itself. The measured turn rate alone is shared
    ({!Sv_rules.Camera_turn}); the tilt's figures are stated anew. GamePilot's
    own. *)

type t = {
  heading : float;  (** degrees clockwise from y *)
  tilt : float;  (** how far down it looks, degrees *)
}
(** Which way the camera looks. *)

val after : t -> right:float * float -> dt_ms:float -> t
(** The camera after the right stick was held so for [dt_ms], a few ms at most:
    the tilt's rate changes with the tilt. *)

type view = {
  behind : float;  (** the camera behind the player, seconds of running *)
  height : float;  (** over the player's feet *)
}
(** Where it stands while it looks down by some tilt: measured, so given by who
    asks and not known here. *)

val foot : t -> behind:float -> player:Sim_geometry.vec -> Sim_geometry.vec
(** The point of the ground under it. *)

type size = { tall : float; wide : float; base : float }
(** A thing's height, width and height off the ground (a flyer's), in seconds of
    running. *)

type box = { left : float; top : float; w : float; h : float }
(** In pixels of the 1920x1080 picture. *)

val shown :
  t ->
  view ->
  player:Sim_geometry.vec ->
  at:Sim_geometry.vec ->
  size ->
  box option
(** Where a thing of this size that stands there is in the picture; none behind
    the camera, or with its middle or its feet out of the picture. Its height is
    drawn as if it faced the camera: near by, taller than an upright one shows.
*)

val horizon_row : t -> float
(** The row at which level ground ends. *)
