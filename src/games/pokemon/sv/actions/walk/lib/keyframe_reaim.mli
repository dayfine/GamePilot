(** Re-aims the camera onto a walk's nearest waypoint key frame after a fled
    wild battle ({!Sv_rules.Keyframe_steer}). GamePilot's own: the fork has no
    such step.

    Area Zero has no readable minimap N, so after fleeing a battle this stands
    still, matches the nearest waypoint, and turns onto its heading (scanning
    around only when allowed). *)

type game_steps = {
  stand_still : unit -> unit;
      (** The sticks let go and the camera left to settle. *)
  read_hits : unit -> Sv_rules.Keyframe_gate.hit list option;
      (** The waypoints' fits on a fresh frame, one per waypoint; [None] with no
          reading. *)
  turn : x:float -> hold_ms:int -> unit;
      (** Hold the right stick at [x] for [hold_ms], then let the camera settle.
      *)
  log : string -> unit;
}
(** What re-aiming reads and does in the game. *)

val most_fixes : int
(** Turns toward a matched waypoint before the walk goes on: 3. *)

val run :
  game_steps ->
  ?scan:bool ->
  rate_deg_per_ms:float ->
  Sv_rules.Keyframe_steer.t ->
  turned:Sv_rules.Keyframe_steer.turned ->
  at_ms:float ->
  (unit, Engine_run.Failure.cause) result
(** Stand and turn until the nearest waypoint reads within tolerance; always
    [Ok]. When [scan] is [false] (default [true]), sweeps only +-45 degrees
    around the starting heading and returns to it if the waypoint is not seen.
*)
