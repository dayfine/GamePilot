(** The body of the hub's stick request, [POST /api/consoles/<id>/manual/stick]
    (docs/design/Hub-Manual-Control.md, "Input route and wire messages"):
    [{"stick": "left"|"right", "x": X, "y": Y, "hold_ms": N}], and its answer.
*)

type t = {
  side : Daemon_tap.side;  (** which stick *)
  x : float;  (** tilt right, -1..1 *)
  y : float;  (** tilt up, -1..1 *)
  tilt : Wire.stick;  (** [x] and [y] as the wire's stick *)
  hold_ms : int;  (** how long the stick is held tilted *)
}
(** One stick tilt asked for. *)

val min_hold_ms : int
(** 20: shorter than a frame or two, a game may not read it. *)

val max_hold_ms : int
(** 1000: a held stick streams short tilts rather than one long one, so a let-go
    key stops the walk at once. *)

val of_body : string -> (t, string) result
(** The request in a body; an error naming the expected shape when a field is
    missing, a tilt is outside -1..1 or the hold outside
    {!min_hold_ms}..{!max_hold_ms}. *)

val done_json : console:string -> t -> Wire.batch_done -> Yojson.Safe.t
(** The answer once the daemon has held it: [console], [stick], [x], [y],
    [hold_ms], [batch_id], [seq] and [t_ms]. *)
