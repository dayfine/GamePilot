(** Camera turn by the minimap's N, ported from
    Inference/Overworld/PokemonSV_DirectionDetector.cpp: turns the camera with
    the right stick until {!Sv_readers.Radar_north} matches the target heading,
    unlocking a north-locked minimap if needed. Differs: compass degrees, not
    radians; a hidden N is nudged or retried, not fatal; a push is sized by the
    last push's turn rate, not a fixed scale; and once a run proves the minimap
    unlocked, its turns stop probing for a lock. *)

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
  minimap_unlocked : unit -> bool;
      (** Whether this checkpoint run has proved the minimap unlocked: a locked
          one always shows its N straight up, and only [unlock_minimap] clicks
          the stick that locks it. [false] before the proof. *)
  record_minimap_unlocked : unit -> unit;
      (** Keeps the proof for [minimap_unlocked]: an N read off north, or an
          unlock made. *)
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

val heading_gap_deg : float -> float -> float
(** Shortest angular distance in degrees (0 to 180) between two compass
    headings. *)

val keep_heading_deg : float
(** Largest heading gap (15 deg) where {!keep_heading} keeps the previous
    heading on [direction_unread]. *)

val keep_heading :
  log:(string -> unit) ->
  prev:float option ->
  heading_deg:float ->
  Engine_run.Failure.cause ->
  (unit, Engine_run.Failure.cause) result
(** On [direction_unread], succeeds and logs when [prev] is within
    {!keep_heading_deg} of [heading_deg]; otherwise returns the failure. *)

val recenter : game_steps -> unit
(** L (160 ms, then 800 ms): the camera swung behind the player, for a walk's
    [recenter]. Not in the fork. *)
