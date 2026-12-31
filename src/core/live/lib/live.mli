(** Live handler: a stdlib-only JSON-RPC client of the daemon.

    One TCP connection to [127.0.0.1:port]; one reader thread parses lines and
    feeds a [Mutex]/[Condition] queue that {!Session} drains. Writes nothing to
    disk (the daemon keeps the wire log). *)

val default_port : int
(** 47900 *)

val run :
  ?port:int ->
  ?client:string ->
  ?run:Wire.Hello_run.t ->
  ?lease:string * int option ->
  ?take_over:bool ->
  (unit -> 'a) ->
  'a
(** Connects, runs the program under {!Session.run} (with its [client], [run],
    [lease] and [take_over]) and closes the connection, which ends any lease it
    held. Raises [Unix.Unix_error] if the daemon is not listening. *)

val run_with_backend :
  ?port:int ->
  ?client:string ->
  ?run:Wire.Hello_run.t ->
  ?lease:string * int option ->
  ?take_over:bool ->
  (Wire.backend -> 'a) ->
  'a
(** {!run}, the program given the daemon's [hello] [backend]
    ({!Session.run_with_backend}). *)

val with_run_stop :
  requested:(unit -> bool) -> request:(unit -> unit) -> (unit -> 'a) -> 'a
(** Honors a runner's stop request at a live RPC wait and records stop
    notifications received from its watch page. *)
