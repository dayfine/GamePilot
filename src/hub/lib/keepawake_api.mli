(** The keep-awake toggle's routes (docs/design/Console-Control.md,
    "Keep-awake"): the hub's console card and a run's watch page turn a
    console's keep-awake on or off with [POST /api/consoles/<id>/keepawake?on=1]
    (or [on=0]), through the same {!Live_run.Keepawake_control} the CLI uses,
    and a watch page finds its console and the toggle in force with
    [GET /api/keepawake?watch_port=N]. The watch page is served from its
    daemon's port, so both answer to other origins ({!cross_origin}); neither
    carries a token. *)

val toggle_of_path : string -> (string * bool) option
(** [Some (console id, on)] for [/api/consoles/<id>/keepawake?on=1] or [?on=0].
*)

val watch_port_of_path : string -> int option
(** [Some port] for [/api/keepawake?watch_port=<port>]. *)

val cross_origin : string -> bool
(** Whether a page on another origin (a watch page) may read the answer to a
    request for this path: the two routes above. *)

val toggled_json :
  Console_claim.Keepawake_toggle.toggled option -> Yojson.Safe.t
(** [{on, seconds, key, by, at_ms}] for the toggle in force, [null] when none is
    (the holder's own default applies). *)

val in_force :
  root:string ->
  Console_config.console ->
  Console_claim.Keepawake_toggle.toggled option
(** The console's toggle in force under the claims [root]; none when there is
    none or its [console.json] cannot be read. *)

val toggle :
  root:string ->
  owner:string ->
  string ->
  on:bool ->
  (Yojson.Safe.t, int * string) result
(** Turns console [id]'s keep-awake on or off as [owner] under the claims
    [root]: [{console, keepawake, daemon}], [daemon] saying what its daemon
    heard. [Error] with an HTTP code: 400 for a bad console ID, 500 when the
    toggle cannot be saved. *)

val find_by_watch_port :
  root:string ->
  Console_config.t ->
  watch_port:int ->
  (Yojson.Safe.t, int * string) result
(** The console whose watch page is on [watch_port] (its daemon's, by its claim,
    else its configured one): [{console, name, keepawake}]. [Error] 404 when
    none is. *)
