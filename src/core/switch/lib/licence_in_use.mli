(** Reader: the Switch's full-screen error 2819-0042 over a dimmed game ("Play
    is being suspended. The virtual game card is being used on another
    system..."), shown when the running game is opened on another Switch. The
    suspended game keeps its unsaved progress until someone closes it. New here,
    no fork code. Read by where its lines end, so for the English message only.
*)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The five probes {!shown} needs, for a game picture at [picture] in the frame
    (the [hello]'s viewport). *)

type shares = {
  ok_edge : float;
  long_line : float;
  line_above : float;
  beside : float;
  below : float;
}
(** Of each box's pixels, 0 to 1: cyan on the OK button's bottom edge; white at
    the end of the message's longest line, and in the same columns of the
    shorter line above it; dark to the right of the message, and below the OK
    button. *)

val shares : Effects.measurements -> shares option
(** [None] when a probe is missing. *)

type limits = {
  ok_edge_min : float;
  long_line_min : float;
  long_line_max : float;
  line_above_max : float;
  beside_min : float;
  below_min : float;
}
(** The least or most of each share on the error screen. *)

val limits : limits
(** What {!shown} holds the shares to. *)

val shown : Effects.measurements -> bool
(** The error screen is up: every share within its limit. [false] when a probe
    is missing. *)

val message : string
(** What a run stopped by this screen gives as its reason, starting with
    [licence_in_use]. *)

val stop_when_shown : picture:Wire.box -> (unit -> 'a) -> 'a
(** The function's result, its waits on the game stopped with {!message} once
    the screen is {!shown} ({!Effects.stop_when}), {!probes} subscribed
    meanwhile. *)
