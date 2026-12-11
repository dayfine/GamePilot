(** A walk's ["end": "gym_icon_door"]: on foot at the minimap Gym icon's bearing
    ({!Sv_readers.Minimap_gym_icon}; the minimap turns with the camera, so it is
    the stick's angle), read again after each {!push_ms} push, until the minimap
    goes (a door's fade, as {!Story_walk.enter_door}). A lost icon keeps the
    last bearing for {!lost_grace_ms}; a walk {!stall_pushes} pushes no closer
    steps aside ({!side_ms}). GamePilot's own: the fork walks into Glaseado Gym
    by timed legs. *)

type game_steps = {
  read_icon : unit -> Sv_readers.Minimap_gym_icon.icon option;
      (** {!Sv_readers.Minimap_gym_icon.read} on a fresh frame. *)
  push : stick:float * float -> hold_ms:int -> bool;
      (** The left stick held at [stick] for [hold_ms], raced against the
          overworld minimap going: [true] when it went. *)
  now : unit -> float;  (** Milliseconds. *)
  failed : string -> string -> Engine_run.Failure.cause;
      (** The walk's failure: its code, then the message. *)
  log : string -> unit;
}
(** What the push reads and does in the game. *)

val push_ms : int
(** How long the stick holds one bearing (400 ms). *)

val lost_grace_ms : int
(** How long the last bearing is kept with no icon read (1.5 s). *)

val limit_ms : int
(** How long the push may take in all (20 s). *)

val stall_pushes : int
(** Fresh reads with the icon no closer (by 1 px) before a side-step (3). *)

val side_ms : int list
(** The side-steps' lengths in turn, right of the bearing then left. *)

val stick_of_bearing : float -> float * float
(** The stick's [(x, y)] for a bearing in degrees clockwise from up. *)

val until_door : game_steps -> (unit, Engine_run.Failure.cause) result
(** [Ok] once a push ends with the overworld gone; [door_failed] when no icon
    reads at the start, when it reads nothing for {!lost_grace_ms}, or after
    {!limit_ms}. *)
