(** Screen-relative timed movement for Sword and Shield. *)

(** The facts the walk uses to stop or continue. *)
type observation =
  | Overworld  (** The game still shows the overworld. *)
  | Endpoint of Engine_rules.Stick_endpoint.t  (** A recognised screen event. *)
  | Battle  (** A battle interrupted movement. *)
  | Unknown  (** The reader could not classify the screen. *)

type screen = {
  at_ms : float;  (** Timestamp of the frame, in milliseconds. *)
  observation : observation;  (** The classified screen. *)
}
(** One read during a walk. *)

type game_steps = {
  submit : Wire.command -> unit;  (** Complete one wire command. *)
  confirm_control : unit -> (unit, Engine_run.Failure.cause) result;
      (** Verify free control with the game's own cue before moving. *)
  read_screen : unit -> screen;  (** Classify the screen after a hold. *)
}
(** What the walk reads and does in the game. *)

val run :
  game_steps -> Swsh_rules.walk -> (unit, Engine_run.Failure.cause) result
(** Hold earlier legs as timed. Slice the last leg until the specified endpoint
    or a failure. Battle, unknown screens and unexpected endpoints stop the
    walk. *)
