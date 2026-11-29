(** The hub's console Stop path, [POST /api/consoles/<id>/stop], with [?force=1]
    for a Stop that kills at once (docs/design/Console-Control.md, "Stopping").
*)

val console_of_path : string -> (string * bool) option
(** The console ID and whether to force, or [None] for any other path. *)
