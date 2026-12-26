(** The camera tap that puts a wide-gap walk back on the heading its waypoint
    key frames want ({!Sv_rules.Keyframe_steer}). GamePilot's own. *)

open Dodge_walk

val turned : setup -> Sv_rules.Keyframe_steer.turned
(** The recording's own camera turn between two of its ms. *)

val recording_ms : state -> start:float -> t_ms:float -> float
(** The recording's ms at [t_ms] of a batch sent at [start]: the way made along
    the line, as the batch's time left is reckoned. *)

val steer_tap :
  setup -> watch -> start:float -> state:state -> t_ms:float -> seen -> unit
(** Sets the watch's tap when a frame of a batch sent at [start] asks for one:
    once the last tap has settled, on a reading not steered on yet, with no
    landmark followed. *)
