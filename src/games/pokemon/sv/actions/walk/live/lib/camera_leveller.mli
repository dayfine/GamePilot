(** What a walk that is led by a {!Sv_dodging.Way_source} wishes of its camera
    while it runs, in small tilts, each some time after the last
    ({!Sv_motion.Camera_level}). One that looks down at grass shows no place to
    go on by: the horizon is brought to about mid-picture, by the grass's end in
    the pictures, or over bare level ground by the camera's own tilt. A level
    one shows ground that falls edge-on: downhill it looks down, whatever the
    pictures show. The walker lays the tilts into its sticks
    ({!Sv_ways.Path_sticks}). GamePilot's own. *)

type t
(** One walk's camera, and what its pictures showed. *)

val make : picture:Wire.box -> when_lost:Sv_motion.Camera_level.ground -> t
(** Before the walk's first picture. [when_lost] is what the ground is taken
    for, unless the walk knows it to be level, once its start, a map or a
    battle's end last told the camera's tilt a while ago. A walk that reads no
    maps is soon lost. *)

val on : t -> Sv_dodging.Way_source.event -> t
(** Keeps where the grass ends in a picture. A battle levels the camera itself:
    after a flee what was seen before it is forgotten. *)

val wish :
  t ->
  Sv_place.Walk_estimate.t ->
  on_level_ground:(t_ms:float -> bool) ->
  downhill:bool ->
  t_ms:float ->
  start_ms:float ->
  Sv_ways.Path_sticks.camera_wish * t
(** Asked at [t_ms], for sticks from [start_ms]; a wish counts as done. Up at
    grass to the picture's top, from far down only on level ground; to level on
    level ground that has shown no grass for a moment. Old pictures ask for
    nothing. [downhill] only down, to a lowered camera's tilt. *)

val camera : t -> Sv_dodging.Way_source.camera
(** All of this, for a source. *)
