(** The recorded frames of a run folder ([frames/index.jsonl], written by the
    daemon's frame_stream.h) and which of them a contact sheet shows
    ([gamepilot runs frames]): frames at least a given time apart, within a time
    window, each labelled with its time and event. *)

type frame = {
  file : string;  (** Its file in [frames/]. *)
  t_ms : float;  (** Daemon-clock time: ms since the daemon started. *)
  step : string;  (** The plan event current then; [""] when none. *)
  why : string;  (** ["tick"], ["step"], ["failure"] or ["kept"]. *)
}
(** One recorded frame, as its index line has it. *)

val of_index : string -> (frame list, string) result
(** The frames of an index's text, one JSON line each; blank lines are skipped.
    [Error] names the first line that is not a frame. *)

type window = {
  every_s : float option;  (** At least this far apart; none: fit [max]. *)
  from_s : float option;  (** No frame before this time, in seconds. *)
  to_s : float option;  (** No frame after this time, in seconds. *)
  max : int;  (** The most frames shown when [every_s] is none. *)
}
(** Which frames a sheet shows. *)

val pick : window -> frame list -> frame list
(** The frames in the window, the first one each, then each next one at least
    [every_s] after the last picked (by default the window's span over [max]).
*)

val label : frame -> string
(** ["1:39 oleana"]: its time as minutes and seconds, its event and, unless it
    is a tick, why it was taken (["2:29 oleana step"]). *)
