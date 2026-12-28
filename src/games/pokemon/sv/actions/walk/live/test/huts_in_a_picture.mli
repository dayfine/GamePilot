(** What the readers of a station's huts find in a made-up picture: grass up to
    one level edge, and perhaps two panels side by side on it. *)

val grass : picture:Wire.box -> (string * Wire.probe_result) list
(** The answers that show where the grass ends. *)

val huts : right:float -> (string * Wire.probe_result) list
(** The answer that shows them this many degrees right of the middle. *)
