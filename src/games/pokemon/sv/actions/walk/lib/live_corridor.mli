(** Live daemon probe wiring for corridor surface edges ({!Corridor_edges}),
    upper-mid wall centering ({!Sv_readers.Far_band}), and 1 Hz visual stall
    detection during Area Zero walks. *)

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
(** Surface sector probes, upper-mid {!Sv_readers.Far_band} probe, and
    cavern wild-Pokémon probe when on [Cave_stone]. *)

val read_rocks :
  Sv_rules.Walk_args.corridor_surface ->
  Effects.measurements ->
  Overworld_camera.pokemon list
(** Obstacle points combining near-ground surface edges and upper-mid dark wall
    asymmetry from {!Sv_readers.Far_band}. *)

val check_stall :
  state ->
  Sv_rules.Walk_args.corridor_surface ->
  t_ms:float ->
  Effects.measurements ->
  (int * float) option
(** Updates the 1 Hz {!Sv_readers.Far_band} MAD stall watch; returns
    [Some (held_ms, open_dir)] (where [open_dir] is [+1.] right or [-1.] left,
    preferring the side with more {!Sv_readers.Corridor_surface} floor before
    falling back to {!Corridor_edges.far_band_open_side}) after 2 consecutive
    still 1-second samples (MAD < 1.5). *)
