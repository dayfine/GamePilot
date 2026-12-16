(** A far landmark the simulated walk follows ([follow] in a plan's walk), as
    the landmark's reader would place it, and a plan's legs cut where their
    recording turns the camera, each piece following a landmark straight down
    its own heading. GamePilot's own, to test re-aiming after a flee
    ({!Sv_walk.Flee_reaim}) offline. *)

type far = {
  aim : Camera_aim.landmark;  (** what the walk aims at *)
  bearing : float;  (** where it stands, a heading on the plane *)
}
(** A landmark so far off that only its bearing counts. *)

val target_x : int
(** The landmark's left edge when the camera looks straight at it. *)

val at : float -> far
(** A landmark at that bearing, aimed when the camera faces it. *)

val sightings : Meadow_world.t -> far -> Camera_aim.sighting list
(** Its placement on this frame, when in the camera's view; [[]] otherwise. *)

val random_heading : Random.State.t -> float
(** A heading anywhere round: where a fled battle leaves the camera. *)

val reaim_steps :
  idle:(right:float * float -> float -> unit) ->
  failed:(string -> string -> Engine_run.Failure.cause) ->
  log:(string -> unit) ->
  Meadow_world.t ->
  far ->
  Sv_walk.Flee_reaim.game_steps
(** Re-aiming in the simulator: [idle ~right ms] runs the world that long with
    the right stick held, the player standing. *)

val stretches :
  dead_ms:float ->
  turn_deg_per_ms:float ->
  Sv_rules.Walk_args.stick_move list ->
  (Sv_rules.Walk_args.stick_move list * far) list
(** A recording cut before each camera turn after its first straight move, each
    piece with a landmark at the heading its turn leaves the camera at (from 0,
    the right stick answering after [dead_ms]). *)
