(** A walk's ["end": "gym_icon_door"] ({!Sv_rules.Walk_args.until}): on foot
    toward the Gym icon on the minimap ({!Sv_readers.Minimap_gym_icon}), the
    stick at the icon's bearing (the minimap turns with the camera, so the
    bearing is the stick's angle), read again after each push of {!push_ms},
    until the overworld minimap disappears (the door's fade, as
    {!Story_walk.enter_door} watches for it). An icon that reads nothing (under
    the radar's beam or the player's dot, at the doors) keeps the last bearing
    for {!lost_grace_ms}. GamePilot's own: the fork walks into Glaseado Gym by
    timed legs. *)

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

val stick_of_bearing : float -> float * float
(** The stick's [(x, y)] for a bearing in degrees clockwise from up. *)

val until_door : game_steps -> (unit, Engine_run.Failure.cause) result
(** [Ok] once a push ends with the overworld gone; [door_failed] when no icon
    reads at the start, when it reads nothing for {!lost_grace_ms}, or after
    {!limit_ms}. *)
