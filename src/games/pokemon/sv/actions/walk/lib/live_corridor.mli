(** Live daemon probe wiring for corridor surface edges ({!Corridor_edges}) and
    1 Hz {!Sv_readers.Far_band} visual stall detection during Area Zero walks.
    GamePilot's own. *)

type state
(** Mutable per-leg visual stall state. *)

(** Outcome of a confirmed 1 Hz visual stall during a leg. *)
type stall_action =
  | Escape of int * float
      (** First confirmed stall: [(held_ms, open_dir)] for one sidestep. *)
  | Abort of int
      (** Second confirmed stall in the same leg: [held_ms], fail fast. *)

val create : unit -> state
(** Fresh stall-watch state for one leg. *)

val probes :
  picture:Wire.box ->
  ?surface:Sv_readers.Corridor_surface.surface ->
  unit ->
  Wire.probe_spec list
(** {!Sv_readers.Far_band} probe, plus {!Sv_readers.Corridor_surface} and cavern
    wild-Pokémon probes when [surface] is set. *)

val read_surface :
  Sv_readers.Corridor_surface.surface ->
  Effects.measurements ->
  Sv_readers.Corridor_surface.reading
(** Live three-sector walkable floor shares for proportional centring. *)

val check_stall :
  state ->
  ?surface:Sv_readers.Corridor_surface.surface ->
  t_ms:float ->
  Effects.measurements ->
  stall_action option
(** Updates the 1 Hz {!Sv_readers.Far_band} MAD stall watch; returns [Escape] on
    the first confirmed stall and [Abort] on the second in the same leg. *)

val escape_commands : float -> Wire.command list
(** Stick presses for the one allowed stall-escape sidestep toward [open_dir]
    ([+1.] right / [-1.] left). *)
