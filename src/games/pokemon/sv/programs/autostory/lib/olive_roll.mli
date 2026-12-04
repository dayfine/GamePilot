(** Olive Roll primitives: aligning to the olive, walking up to it, and pushing
    it forward, ported from
    [VideoGames/PokemonSV/Inference/Overworld/PokemonSV_OliveDetector.cpp] in
    the fork. Uses a 0.025 horizontal alignment tolerance (widened from 0.01) to
    avoid oscillating around the minimum strafe step. *)

(** Why an olive operation stopped early. *)
type fail_reason =
  | No_olive_detected  (** No olive blob seen after two attempts. *)
  | Olive_stuck  (** Three pushes left the olive in the same spot. *)
  | Failed_walk_to_olive  (** Could not reach [y > 0.515] within 20 steps. *)
  | Failed_push_total_distance
      (** Did not cover the requested forward distance within 10 cycles. *)
  | Camera_failed of Engine_run.Failure.cause
      (** Turning the camera to the requested heading failed. *)

(** Outcome of pushing the olive forward. *)
type push_outcome =
  | Walked of int  (** Milliseconds walked toward the target distance. *)
  | Course_finished
      (** The minimap disappeared (olive crossed the finish line). *)

type game_steps = {
  read_olive : unit -> Sv_readers.Olive_detector.box option;
  read_overworld : unit -> bool;
  face : heading_deg:float -> (unit, Engine_run.Failure.cause) result;
  submit : Wire.command list -> unit;
  log : string -> unit;
}
(** What the olive-roll actions read and do in the game. *)

val fail_reason_to_string : fail_reason -> string
(** Human-readable description of a {!fail_reason}. *)

val deg_of_pa_rad : float -> float
(** Converts the fork's counter-clockwise radian bearing to {!Camera_turn}'s
    clockwise degree bearing. *)

val align_to_olive :
  game_steps ->
  ?stop_on_no_minimap:bool ->
  heading_deg:float ->
  unit ->
  (Sv_readers.Olive_detector.box option, fail_reason) result
(** Faces [heading_deg] and strafes left/right until the olive is centred
    ([|cx - 0.5| < 0.025]) or 10 attempts elapse. Returns [Ok None] when
    [stop_on_no_minimap] is set and the minimap disappears. *)

val walk_up_to_olive :
  game_steps ->
  ?stop_on_no_minimap:bool ->
  unit ->
  (push_outcome, fail_reason) result
(** Steps forward until the olive centre reaches [y > 0.515], returning the
    weighted milliseconds walked (or {!Course_finished}). *)

val push_olive_forward :
  game_steps ->
  ?stop_on_no_minimap:bool ->
  heading_deg:float ->
  total_ms:int ->
  push_ms:int ->
  unit ->
  (push_outcome, fail_reason) result
(** Alternates {!align_to_olive}, {!walk_up_to_olive}, and forward pushes until
    [total_ms] of forward distance has been covered or the course finishes. *)
