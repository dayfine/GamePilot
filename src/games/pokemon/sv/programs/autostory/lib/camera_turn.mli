(** The fork's DirectionDetector::change_direction
    (Inference/Overworld/PokemonSV_DirectionDetector.cpp): turn the camera with
    the right stick until the minimap's N ({!Sv_readers.Radar_north}) puts the
    camera within 0.0105 rad of a bearing. At most 20 pushes: each sideways
    (left to turn clockwise), held the gap times 640 ms per radian (320 once
    within 0.05), 64 ms at least, then 800 ms centred, pushed 1 over the push's
    number (0.5 over once within 0.05), 0.117 at least. When the N first reads
    within 0.1 of north, the minimap may be locked north-up: a push left 800 ms,
    and if it still reads north, the minimap is unlocked ([unlock_minimap]) and
    the count starts again. After 20 pushes it stops where it is, as the fork's
    does. *)

type game_steps = {
  read_bearing : unit -> float option;
      (** {!Sv_readers.Radar_north.read} on the latest frame. *)
  submit : Story_input.submit;
  unlock_minimap : unit -> (unit, Engine_run.Failure.cause) result;
      (** The fork's unlock: the map opened, the right stick's click twice, B,
          then B until the overworld. *)
  log : string -> unit;
}
(** What turning reads and does in the game. *)

val face : game_steps -> float -> (unit, Engine_run.Failure.cause) result
(** [face steps bearing]: the camera faces [bearing] (radians clockwise from
    north); [direction_unread] when the N does not read. *)

val gap : current:float -> target:float -> float
(** The turn from [current] to [target], in (-pi, pi]. *)
