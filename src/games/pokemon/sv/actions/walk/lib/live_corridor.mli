(** Live daemon probe wiring for corridor surface edges ({!Corridor_edges}) and
    visual stall detection ({!Visual_stall}) during Area Zero walks. *)

type state
(** Mutable per-batch visual stall state. *)

val create : unit -> state
(** Fresh corridor state for one batch. *)

val surface_of :
  Sv_rules.Walk_args.corridor_surface -> Sv_readers.Corridor_surface.surface
(** Maps a plan's corridor surface to its reader palette. *)

val probes :
  picture:Wire.box ->
  Sv_rules.Walk_args.corridor_surface ->
  Wire.probe_spec list
(** Surface sector probes plus lower-ground optical-flow stall probes. *)

val read_rocks :
  Sv_rules.Walk_args.corridor_surface ->
  Effects.measurements ->
  Overworld_camera.pokemon list
(** Obstacle points from the surface sectors where walkable floor drops out. *)

val check_stall :
  state -> t_ms:float -> Effects.measurements -> int option
(** Updates the stall watch; returns [Some held_ms] once stalled for
    {!Visual_stall.stall_ms}. *)
