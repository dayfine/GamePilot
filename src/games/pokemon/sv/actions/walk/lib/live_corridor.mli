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

val read_surface :
  Sv_rules.Walk_args.corridor_surface ->
  Effects.measurements ->
  Sv_readers.Corridor_surface.reading
(** Live three-sector walkable floor shares for proportional corridor
    centering. *)

val read_rocks :
  Sv_rules.Walk_args.corridor_surface ->
  Effects.measurements ->
  Overworld_camera.pokemon list
(** Obstacle points from upper-mid dark wall asymmetry (outdoor surfaces only;
    near-ground centering uses {!read_surface} directly without rock memory). *)

val check_stall :
  state ->
  Sv_rules.Walk_args.corridor_surface ->
  t_ms:float ->
  Effects.measurements ->
  (int * float) option
(** Updates the 1 Hz {!Sv_readers.Far_band} MAD stall watch; returns
    [Some (held_ms, open_dir)] ([+1.] right / [-1.] left) after 2 still 1 s
    samples (MAD < 1.5). *)
