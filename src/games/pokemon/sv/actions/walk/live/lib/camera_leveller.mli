(** What a walk that is led by a {!Sv_dodging.Way_source} wishes of its camera
    while it runs: one that looks down at grass shows no place to go on by. The
    horizon is brought to about mid-picture ({!Sv_motion.Camera_level}) by small
    tilts, each some time after the last and worked out from what a picture
    showed. The walker lays them into its sticks ({!Sv_ways.Path_sticks}).
    GamePilot's own. *)

type t
(** One walk's camera, and what its pictures showed. *)

val make : picture:Wire.box -> t
(** Before the walk's first picture. *)

val on : t -> Sv_dodging.Way_source.event -> t
(** Keeps where the grass ends in a picture. A battle levels the camera itself:
    after a flee what was seen before it is forgotten. *)

val wish :
  t ->
  Sv_place.Walk_estimate.t ->
  on_level_ground:(t_ms:float -> bool) ->
  t_ms:float ->
  start_ms:float ->
  Sv_ways.Path_sticks.camera_wish * t
(** Asked at [t_ms], for sticks that start at [start_ms]; a wish counts as done.
    [As_it_is] too by an old picture, by one without grass, or soon after a
    tilt. Grass that fills the picture of a camera that looks far down has it
    look up only on level ground, or once maps have read none for a while. *)

val camera : t -> Sv_dodging.Way_source.camera
(** All of this, for a source. *)
