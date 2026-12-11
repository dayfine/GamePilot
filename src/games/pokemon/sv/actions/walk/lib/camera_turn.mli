(** Camera turn by the minimap's N, ported from
    Inference/Overworld/PokemonSV_DirectionDetector.cpp: turns the camera with
    the right stick until {!Sv_readers.Radar_north} matches the target heading,
    unlocking a north-locked minimap if needed.

    Where it differs: headings are compass degrees clockwise from north (the
    fork uses radians running the opposite way), and a hidden N is nudged or
    retried instead of failing immediately; a push after a measured one is sized
    by that push's turn rate, not by the fork's fixed scale. *)

type game_steps = {
  read_north : unit -> float option;
      (** {!Sv_readers.Radar_north.read} on the latest frame: the N's angle. *)
  read_north_by_map : unit -> float option;
      (** The N's angle from the minimap matched against the map near the player
          ({!Sv_readers.Minimap_heading.read}), for an N the nudge and the waits
          did not uncover; [None] where no map is known. *)
  submit : Sv_actions.Story_input.submit;
  unlock_minimap : unit -> (unit, Engine_run.Failure.cause) result;
      (** The fork's unlock: the map opened, the right stick's click twice, B,
          then B until the overworld. *)
  log : string -> unit;
}
(** What turning reads and does in the game. *)

val face :
  game_steps -> heading_deg:float -> (unit, Engine_run.Failure.cause) result
(** [face steps ~heading_deg]: the camera faces [heading_deg] (compass degrees,
    clockwise from north); [direction_unread] when the N does not read. *)

val heading_of_north_angle : float -> float
(** The camera's compass heading (degrees, 0 to under 360) for the N at that
    angle (radians), as {!Sv_readers.Radar_north} reads it. *)

val gap : current:float -> target:float -> float
(** The turn from [current] to [target], in (-pi, pi]. *)

val recenter : game_steps -> unit
(** L (160 ms, then 800 ms): the camera swung behind the player, for a walk's
    [recenter]. Not in the fork. *)
