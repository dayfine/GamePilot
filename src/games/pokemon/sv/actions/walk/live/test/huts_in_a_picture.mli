(** What the readers of a station's huts find in a made-up picture: grass up to
    one level edge, and perhaps two panels side by side on it. The edge is
    [lower] pixels lower than usual, 0 unless given. *)

val grass :
  ?lower:float -> picture:Wire.box -> unit -> (string * Wire.probe_result) list
(** The answers that show where the grass ends. *)

val huts :
  ?lower:float -> right:float -> unit -> (string * Wire.probe_result) list
(** The answer that shows them this many degrees right of the middle. *)
