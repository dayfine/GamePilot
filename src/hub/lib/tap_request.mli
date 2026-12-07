(** The body of the hub's tap request, [POST /api/consoles/<id>/manual/press]
    (docs/design/Hub-Manual-Control.md, "Input route and wire messages"):
    [{"button": NAME}], and its answer. *)

val of_body : string -> (Wire.button, string) result
(** The protocol button the body names; an error naming the expected shape. *)

val done_json :
  console:string -> Wire.button -> Wire.batch_done -> Yojson.Safe.t
(** The answer once the daemon has pressed it: [console], [button], [batch_id],
    [seq] and [t_ms]. *)
