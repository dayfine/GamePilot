(** Sightings directly ahead at the start of a walk that has companions are
    placed as friendly tracks so continuity absorbs them as they walk along.
    GamePilot's own. *)

type t
(** Whether opening sightings are still seeded as companions, and where the walk
    started on its plane. *)

val make : enabled:bool -> t
(** Enables seeding from the first look when [enabled] is [true]. *)

val carried :
  t -> from:Sv_motion.Plane_frame.t -> onto:Sv_motion.Plane_frame.t -> t
(** Carries the start position when the walk's plane is laid anew. *)

val partition :
  t ->
  at:float * float ->
  Overworld_camera.pokemon list ->
  t * Overworld_camera.pokemon list * Overworld_camera.pokemon list
(** Splits a frame's sightings into [(next, companions, pokemon)]: while the
    player is still on the start pad, sightings ahead are companions. *)
