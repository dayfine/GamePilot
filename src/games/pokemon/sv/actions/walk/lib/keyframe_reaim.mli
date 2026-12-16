(** The camera turned back onto a walk's waypoint key frames after a wild battle
    it fled ({!Sv_rules.Keyframe_steer}). GamePilot's own: the fork has no such
    step.

    A battle turns the player to face the Pokémon, and the camera a flee leaves
    points at a heading of its own; Area Zero has no minimap N to face back by.
    Here the player stands, the waypoint nearest the recording's place is
    matched, and the camera turned by the heading it reads off; when it does not
    match, the camera turns right in about 45-degree steps until it does (once
    round at most). A waypoint never found leaves the walk to go on as it faces,
    with a log line: the walk's key-frame end still fails a walk that went
    astray. *)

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
  rate_deg_per_ms:float ->
  Sv_rules.Keyframe_steer.t ->
  turned:Sv_rules.Keyframe_steer.turned ->
  at_ms:float ->
  (unit, Engine_run.Failure.cause) result
(** Stand, then turn until the nearest waypoint reads within its tolerance:
    always [Ok], the walk going on as it faces when the waypoint is not found
    once round or does not settle in {!most_fixes} turns. [rate_deg_per_ms] is
    the standing camera's. *)
