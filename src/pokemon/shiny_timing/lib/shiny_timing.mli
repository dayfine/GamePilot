(** Shared visual-only shiny timing classification and frame-watching loop for
    battle-opening encounter detectors. *)

(** Visual-only shiny verdict for a wild encounter. *)
type verdict =
  | Shiny  (** Measured duration fell within the shiny delay window. *)
  | Not_shiny  (** Measured duration fell outside the shiny delay window. *)
  | Unknown  (** Watching did not finish or no duration was measured. *)

type thresholds = {
  shiny_delay_ms : float;  (** Expected duration in ms when shiny. *)
  min_margin_ms : float;  (** Allowed margin below [shiny_delay_ms] in ms. *)
  max_margin_ms : float;  (** Allowed margin above [shiny_delay_ms] in ms. *)
}
(** Inclusive timing window around [shiny_delay_ms] for classifying a duration.
*)

val gap_since : t_ms:float -> float option -> float option
(** Elapsed duration in ms from a recorded start timestamp to [t_ms], or [None]
    when no start was recorded or [t_ms] precedes it. *)

val classify_ms :
  thresholds:thresholds -> finished:bool -> float option -> verdict
(** Classifies an optional measured duration against [thresholds], returning
    {!Unknown} when [finished] is [false] or no duration was measured. *)

val verdict_to_string : verdict -> string
(** Short lowercase name of a verdict ([shiny], [not_shiny], [unknown]). *)

val format_ms : float option -> string
(** Formats an optional duration in ms rounded to an integer, or ["none"]. *)

val detect :
  probes:Wire.probe_spec list ->
  timeout_ms:int ->
  init:'state ->
  step:(frame:Effects.measurements -> 'state -> 'state) ->
  is_finished:('state -> bool) ->
  classify:('state -> 'reading) ->
  unit ->
  'reading
(** Subscribes [probes], advances a game-specific state machine on each frame
    until [is_finished] holds or [timeout_ms] elapses, and classifies the final
    state. *)
